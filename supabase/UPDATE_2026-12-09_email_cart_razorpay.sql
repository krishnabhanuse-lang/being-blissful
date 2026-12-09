-- BEING BLISSFUL™ — email login, settings, cart, Razorpay checkout and student activity tracking.
-- Run once in Supabase → SQL Editor if you ran ALL_IN_ONE_SETUP.sql before 9 Dec 2026 (safe to run twice).
-- New projects: ALL_IN_ONE_SETUP.sql already includes this.

-- BEING BLISSFUL™ — email OTP sign-up, student settings, cart, Razorpay orders, activity tracking.
-- Idempotent: safe to run more than once.

-- ───────── Profile: optional mobile number + LMS settings ─────────
alter table public.profiles add column if not exists settings jsonb not null default '{}'::jsonb;
do $$ begin
  alter table public.profiles add constraint profiles_settings_object check (jsonb_typeof(settings) = 'object');
exception when duplicate_object then null; end $$;
grant update (phone, settings) on public.profiles to authenticated;

drop function if exists public.get_my_profile();
create function public.get_my_profile()
returns table (id uuid, full_name text, phone text, email text, avatar_url text, bio text,
               onboarded boolean, is_blocked boolean, is_admin boolean, settings jsonb)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name, p.phone, p.email, p.avatar_url, p.bio, p.onboarded, p.is_blocked,
         public.is_admin(), p.settings
  from public.profiles p where p.id = auth.uid();
$$;
revoke execute on function public.get_my_profile() from public, anon;
grant execute on function public.get_my_profile() to authenticated;

-- ───────── Activity log ─────────
create table if not exists public.activity_log (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references public.profiles (id) on delete cascade,
  event        text not null check (event ~ '^[a-z_]{2,40}$'),
  entity_type  text check (entity_type is null or entity_type ~ '^[a-z_]{2,30}$'),
  entity_id    uuid,
  meta         jsonb not null default '{}'::jsonb check (jsonb_typeof(meta) = 'object' and pg_column_size(meta) < 4000),
  created_at   timestamptz not null default now()
);
create index if not exists activity_user_idx on public.activity_log (user_id, created_at desc);
create index if not exists activity_time_idx on public.activity_log (created_at desc);
create index if not exists activity_event_idx on public.activity_log (event, created_at desc);
alter table public.activity_log enable row level security;
revoke all on public.activity_log from anon, authenticated;
grant select on public.activity_log to authenticated;
drop policy if exists activity_select on public.activity_log;
create policy activity_select on public.activity_log for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create or replace function public.write_activity(p_user uuid, p_event text, p_entity_type text default null,
  p_entity_id uuid default null, p_meta jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.activity_log (user_id, event, entity_type, entity_id, meta)
  select p_user, p_event, p_entity_type, p_entity_id, coalesce(p_meta, '{}'::jsonb)
  where p_user is not null and exists (select 1 from public.profiles where id = p_user);
$$;
revoke execute on function public.write_activity(uuid, text, text, uuid, jsonb) from public, anon, authenticated;

-- Events the app may report itself (everything else is recorded by triggers on the server).
create or replace function public.log_activity(p_event text, p_entity_type text default null,
  p_entity_id uuid default null, p_meta jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Not authorized' using errcode = '42501'; end if;
  if p_event not in ('login', 'app_open', 'view_course', 'view_lesson', 'open_resource', 'checkout_started',
                     'checkout_failed', 'checkout_cancelled', 'search', 'settings_changed', 'logout') then
    raise exception 'Unknown event';
  end if;
  -- simple flood guard: at most 300 client events per user per hour
  if (select count(*) from public.activity_log where user_id = auth.uid()
        and created_at > now() - interval '1 hour') >= 300 then return; end if;
  perform public.write_activity(auth.uid(), p_event, p_entity_type, p_entity_id, coalesce(p_meta, '{}'::jsonb));
end $$;
grant execute on function public.log_activity(text, text, uuid, jsonb) to authenticated;

create or replace function public.track_activity() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  case tg_table_name
    when 'profiles' then
      perform public.write_activity(new.id, 'signed_up', null, null,
        jsonb_build_object('email', new.email, 'phone', new.phone));
    when 'enrollments' then
      if tg_op = 'INSERT' or (old.status is distinct from new.status) then
        perform public.write_activity(new.user_id,
          case when new.status = 'active' then 'enrolled' else 'enrollment_' || new.status::text end,
          'course', new.course_id, jsonb_build_object('source', new.source));
      end if;
    when 'lesson_progress' then
      if tg_op = 'INSERT' then
        perform public.write_activity(new.user_id, 'lesson_started', 'lesson', new.lesson_id,
          jsonb_build_object('course_id', new.course_id));
      end if;
      if new.completed and (tg_op = 'INSERT' or not old.completed) then
        perform public.write_activity(new.user_id, 'lesson_completed', 'lesson', new.lesson_id,
          jsonb_build_object('course_id', new.course_id));
      end if;
    when 'purchase_requests' then
      if tg_op = 'INSERT' and new.provider = 'manual' then
        perform public.write_activity(new.user_id, 'payment_submitted', 'course', new.course_id,
          jsonb_build_object('amount_inr', new.amount_inr, 'reference', new.provider_ref));
      end if;
    when 'community_posts' then
      perform public.write_activity(new.author_id, 'posted', 'post', new.id, '{}'::jsonb);
    when 'post_comments' then
      perform public.write_activity(new.author_id, 'commented', 'post', new.post_id, '{}'::jsonb);
    when 'workshop_attendance' then
      perform public.write_activity(new.user_id, 'joined_workshop', 'workshop', new.workshop_id, '{}'::jsonb);
    when 'cart_items' then
      if tg_op = 'INSERT' then
        perform public.write_activity(new.user_id, 'added_to_cart', 'course', new.course_id, '{}'::jsonb);
      else
        perform public.write_activity(old.user_id, 'removed_from_cart', 'course', old.course_id, '{}'::jsonb);
      end if;
    else null;
  end case;
  return coalesce(new, old);
end $$;
revoke execute on function public.track_activity() from public, anon, authenticated;

drop trigger if exists profiles_activity on public.profiles;
create trigger profiles_activity after insert on public.profiles for each row execute function public.track_activity();
drop trigger if exists enrollments_activity on public.enrollments;
create trigger enrollments_activity after insert or update of status on public.enrollments
  for each row execute function public.track_activity();
drop trigger if exists lesson_progress_activity on public.lesson_progress;
create trigger lesson_progress_activity after insert or update of completed on public.lesson_progress
  for each row execute function public.track_activity();
drop trigger if exists purchase_requests_activity on public.purchase_requests;
create trigger purchase_requests_activity after insert on public.purchase_requests
  for each row execute function public.track_activity();
drop trigger if exists community_posts_activity on public.community_posts;
create trigger community_posts_activity after insert on public.community_posts
  for each row execute function public.track_activity();
drop trigger if exists post_comments_activity on public.post_comments;
create trigger post_comments_activity after insert on public.post_comments
  for each row execute function public.track_activity();
drop trigger if exists workshop_attendance_activity on public.workshop_attendance;
create trigger workshop_attendance_activity after insert on public.workshop_attendance
  for each row execute function public.track_activity();

-- ───────── Cart ─────────
create table if not exists public.cart_items (
  user_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  course_id  uuid not null references public.courses (id) on delete cascade,
  added_at   timestamptz not null default now(),
  primary key (user_id, course_id)
);
alter table public.cart_items enable row level security;
revoke all on public.cart_items from anon, authenticated;
grant select, delete on public.cart_items to authenticated;
grant insert (course_id) on public.cart_items to authenticated;
drop policy if exists cart_select on public.cart_items;
drop policy if exists cart_insert on public.cart_items;
drop policy if exists cart_delete on public.cart_items;
create policy cart_select on public.cart_items for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy cart_insert on public.cart_items for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user()
              and exists (select 1 from public.courses c where c.id = course_id and c.is_published
                          and not c.is_free and c.price_inr > 0)
              and not exists (select 1 from public.enrollments e where e.user_id = auth.uid()
                              and e.course_id = cart_items.course_id and e.status = 'active'
                              and (e.expires_at is null or e.expires_at > now())));
create policy cart_delete on public.cart_items for delete to authenticated using (user_id = auth.uid());
drop trigger if exists cart_items_activity on public.cart_items;
create trigger cart_items_activity after insert or delete on public.cart_items
  for each row execute function public.track_activity();

-- ───────── Razorpay orders ─────────
-- Rows are written only by the Edge Functions (service role). Students read their own; admins read all.
create table if not exists public.payment_orders (
  id                   uuid primary key default gen_random_uuid(),
  user_id              uuid not null references public.profiles (id) on delete cascade,
  provider             public.payment_provider not null default 'razorpay',
  provider_order_id    text unique,
  provider_payment_id  text unique,
  amount_paise         integer not null check (amount_paise > 0),
  currency             text not null default 'INR',
  course_ids           uuid[] not null check (cardinality(course_ids) between 1 and 50),
  status               text not null default 'created' check (status in ('created', 'paid', 'failed')),
  failure_reason       text,
  created_at           timestamptz not null default now(),
  paid_at              timestamptz
);
create index if not exists payment_orders_user_idx on public.payment_orders (user_id, created_at desc);
create index if not exists payment_orders_status_idx on public.payment_orders (status, created_at desc);
alter table public.payment_orders enable row level security;
revoke all on public.payment_orders from anon, authenticated;
grant select on public.payment_orders to authenticated;
drop policy if exists orders_select on public.payment_orders;
create policy orders_select on public.payment_orders for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- Called by the create-order Edge Function (service role) with the caller's user id.
-- Prices come from the database, never from the app.
create or replace function public.prepare_razorpay_order(p_user_id uuid, p_course_ids uuid[])
returns table (order_id uuid, amount_paise integer, course_titles text[])
language plpgsql security definer set search_path = '' as $$
declare v_ids uuid[]; v_total numeric; v_titles text[]; v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = p_user_id and not is_blocked) then
    raise exception 'Account not allowed to buy';
  end if;
  select array_agg(c.id order by c.title), sum(c.price_inr), array_agg(c.title order by c.title)
    into v_ids, v_total, v_titles
    from public.courses c
   where c.id = any(p_course_ids) and c.is_published and not c.is_free and c.price_inr > 0
     and not exists (select 1 from public.enrollments e where e.user_id = p_user_id and e.course_id = c.id
                     and e.status = 'active' and (e.expires_at is null or e.expires_at > now()));
  if v_ids is null then raise exception 'Nothing to pay for: these courses are free or already yours'; end if;
  insert into public.payment_orders (user_id, amount_paise, course_ids)
  values (p_user_id, (round(v_total * 100))::integer, v_ids) returning id into v_id;
  return query select v_id, (round(v_total * 100))::integer, v_titles;
end $$;

create or replace function public.attach_razorpay_order(p_order_id uuid, p_provider_order_id text)
returns void language sql security definer set search_path = '' as $$
  update public.payment_orders set provider_order_id = p_provider_order_id
   where id = p_order_id and provider_order_id is null;
$$;

-- Manual requests are checked and priced by this trigger. Online (Razorpay) rows are written only by
-- complete_razorpay_order() after a verified payment, so they keep their approved status.
-- Clients cannot set provider (no column grant), so their rows are always 'manual'.
create or replace function public.purchase_requests_before_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record;
begin
  if new.provider <> 'manual' then return new; end if;
  select * into c from public.courses where id = new.course_id;
  if not found or not c.is_published then raise exception 'Course not available'; end if;
  if c.is_free then raise exception 'This course is free'; end if;
  if exists (select 1 from public.enrollments e where e.user_id = new.user_id
             and e.course_id = new.course_id and e.status = 'active'
             and (e.expires_at is null or e.expires_at > now())) then
    raise exception 'Already enrolled';
  end if;
  new.amount_inr := c.price_inr;
  new.status := 'pending';
  new.reviewed_by := null; new.reviewed_at := null; new.admin_note := null;
  return new;
end $$;

-- Called after the Edge Function has verified Razorpay's signature. Idempotent.
create or replace function public.complete_razorpay_order(p_provider_order_id text, p_payment_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare o record; c uuid; v_req uuid; v_price numeric;
begin
  select * into o from public.payment_orders where provider_order_id = p_provider_order_id for update;
  if not found then raise exception 'Unknown order'; end if;
  if o.status = 'paid' then return jsonb_build_object('status', 'already_paid', 'course_ids', o.course_ids); end if;
  update public.payment_orders set status = 'paid', provider_payment_id = p_payment_id, paid_at = now(),
                                   failure_reason = null
   where id = o.id;
  foreach c in array o.course_ids loop
    select price_inr into v_price from public.courses where id = c;
    -- close any pending manual request for the same course first (one-pending rule)
    update public.purchase_requests set status = 'cancelled'
     where user_id = o.user_id and course_id = c and status = 'pending';
    insert into public.purchase_requests (user_id, course_id, amount_inr, provider, provider_ref, status,
                                          admin_note, reviewed_at)
    values (o.user_id, c, coalesce(v_price, 0), 'razorpay', p_payment_id || ':' || c::text, 'approved',
            'Paid online via Razorpay (order ' || p_provider_order_id || ')', now())
    returning id into v_req;
    perform public.grant_enrollment(o.user_id, c, 'purchase', null, v_req);
  end loop;
  delete from public.cart_items where user_id = o.user_id and course_id = any(o.course_ids);
  perform public.write_activity(o.user_id, 'payment_succeeded', 'order', o.id,
    jsonb_build_object('amount_inr', o.amount_paise / 100.0, 'payment_id', p_payment_id, 'courses', cardinality(o.course_ids)));
  return jsonb_build_object('status', 'paid', 'course_ids', o.course_ids);
end $$;

create or replace function public.fail_razorpay_order(p_provider_order_id text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare o record;
begin
  update public.payment_orders set status = 'failed', failure_reason = left(p_reason, 500)
   where provider_order_id = p_provider_order_id and status = 'created' returning * into o;
  if found then
    perform public.write_activity(o.user_id, 'payment_failed', 'order', o.id, jsonb_build_object('reason', left(p_reason, 200)));
  end if;
end $$;

revoke execute on function public.prepare_razorpay_order(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function public.attach_razorpay_order(uuid, text) from public, anon, authenticated;
revoke execute on function public.complete_razorpay_order(text, text) from public, anon, authenticated;
revoke execute on function public.fail_razorpay_order(text, text) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.prepare_razorpay_order(uuid, uuid[]), public.attach_razorpay_order(uuid, text),
      public.complete_razorpay_order(text, text), public.fail_razorpay_order(text, text) to service_role;
  end if;
end $$;

-- ───────── Admin: activity feed, orders, dashboard ─────────
create or replace function public.admin_activity(p_user_id uuid default null, p_event text default null,
  p_limit integer default 200, p_before timestamptz default null)
returns table (id bigint, created_at timestamptz, user_id uuid, user_name text, user_email text, event text,
               entity_type text, entity_id uuid, entity_title text, meta jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query
    select a.id, a.created_at, a.user_id, p.full_name, p.email, a.event, a.entity_type, a.entity_id,
           case a.entity_type
             when 'course'   then (select c.title from public.courses c where c.id = a.entity_id)
             when 'lesson'   then (select l.title from public.lessons l where l.id = a.entity_id)
             when 'workshop' then (select w.title from public.workshops w where w.id = a.entity_id)
             when 'post'     then (select left(cp.body, 80) from public.community_posts cp where cp.id = a.entity_id)
           end,
           a.meta
      from public.activity_log a join public.profiles p on p.id = a.user_id
     where (p_user_id is null or a.user_id = p_user_id)
       and (p_event is null or a.event = p_event)
       and (p_before is null or a.created_at < p_before)
     order by a.created_at desc
     limit least(greatest(p_limit, 1), 1000);
end $$;

create or replace function public.admin_list_orders(p_status text default null, p_limit integer default 200)
returns table (id uuid, created_at timestamptz, paid_at timestamptz, status text, amount_inr numeric,
               provider_order_id text, provider_payment_id text, failure_reason text,
               user_id uuid, student_name text, student_email text, student_phone text, course_titles text[])
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query
    select o.id, o.created_at, o.paid_at, o.status, o.amount_paise / 100.0, o.provider_order_id,
           o.provider_payment_id, o.failure_reason, o.user_id, p.full_name, p.email, p.phone,
           (select array_agg(c.title) from public.courses c where c.id = any(o.course_ids))
      from public.payment_orders o join public.profiles p on p.id = o.user_id
     where p_status is null or o.status = p_status
     order by o.created_at desc
     limit least(greatest(p_limit, 1), 1000);
end $$;

create or replace function public.admin_dashboard_stats()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return jsonb_build_object(
    'students',            (select count(*) from public.profiles p where not exists (select 1 from public.admin_users a where a.user_id = p.id)),
    'new_students_7d',     (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'active_today',        (select count(distinct user_id) from public.activity_log where created_at > now() - interval '24 hours'),
    'active_enrollments',  (select count(*) from public.enrollments where status = 'active'),
    'pending_payments',    (select count(*) from public.purchase_requests where status = 'pending'),
    'revenue_30d',         (select coalesce(sum(amount_inr), 0) from public.purchase_requests
                             where status = 'approved' and reviewed_at > now() - interval '30 days'),
    'online_orders_30d',   (select count(*) from public.payment_orders where status = 'paid' and paid_at > now() - interval '30 days'),
    'carts_open',          (select count(distinct user_id) from public.cart_items),
    'published_courses',   (select count(*) from public.courses where is_published),
    'lessons',             (select count(*) from public.lessons),
    'lessons_completed_7d',(select count(*) from public.activity_log where event = 'lesson_completed' and created_at > now() - interval '7 days'),
    'open_reports',        (select count(*) from public.content_reports where status = 'open'),
    'upcoming_workshops',  (select count(*) from public.workshops where starts_at > now()),
    'posts_7d',            (select count(*) from public.community_posts where created_at > now() - interval '7 days'),
    'messages_7d',         (select count(*) from public.messages where created_at > now() - interval '7 days'),
    'pending_invites',     (select count(*) from public.student_invites where claimed_by is null));
end $$;

do $$
declare f text;
begin
  foreach f in array array['public.admin_activity(uuid, text, integer, timestamptz)',
                           'public.admin_list_orders(text, integer)', 'public.admin_dashboard_stats()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- Realtime for the cart badge (ignore if the publication is missing, e.g. in tests)
do $$ begin
  alter publication supabase_realtime add table public.cart_items;
exception when others then null; end $$;
