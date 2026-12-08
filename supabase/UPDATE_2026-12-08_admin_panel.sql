-- BEING BLISSFUL™ — admin panel update.
-- Run in Supabase → SQL Editor if you ran ALL_IN_ONE_SETUP.sql before 8 Dec 2026 (safe to run twice).
-- New projects: ALL_IN_ONE_SETUP.sql already includes this.

-- BEING BLISSFUL™ — admin panel support: dashboard stats, protected-field readers,
-- CSV student import (invites), progress reports, moderation queue, notification broadcast,
-- and a public media bucket for course thumbnails / workshop covers.

-- ───────── Student invites (CSV import) ─────────
-- A CSV row for someone who has not signed up yet becomes an invite. When that phone number
-- signs up, handle_new_user() fills the profile and grants the listed courses (source csv_import).
create table if not exists public.student_invites (
  phone        text primary key check (phone ~ '^\+91[6-9][0-9]{9}$'),
  full_name    text not null default '' check (char_length(full_name) <= 100),
  email        text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  course_ids   uuid[] not null default '{}',
  invited_by   uuid references public.profiles (id) on delete set null,
  claimed_by   uuid references public.profiles (id) on delete set null,
  claimed_at   timestamptz,
  created_at   timestamptz not null default now()
);
alter table public.student_invites enable row level security;
revoke all on public.student_invites from anon, authenticated;
grant select, delete on public.student_invites to authenticated;
drop policy if exists invites_admin on public.student_invites;
create policy invites_admin on public.student_invites for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_phone text; v_inv record; v_course uuid;
begin
  v_phone := case when new.phone is null or new.phone = '' then null
                  when new.phone like '+%' then new.phone else '+' || new.phone end;
  insert into public.profiles (id, phone, email, full_name)
  values (new.id, v_phone, nullif(new.email, ''), coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;

  if v_phone is not null then
    select * into v_inv from public.student_invites where phone = v_phone and claimed_by is null for update;
    if found then
      update public.profiles
         set full_name = case when full_name = '' then v_inv.full_name else full_name end,
             email = coalesce(email, v_inv.email)
       where id = new.id;
      foreach v_course in array v_inv.course_ids loop
        if exists (select 1 from public.courses where id = v_course) then
          perform public.grant_enrollment(new.id, v_course, 'csv_import', v_inv.invited_by);
        end if;
      end loop;
      update public.student_invites set claimed_by = new.id, claimed_at = now() where phone = v_phone;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- p_rows: [{"phone":"9876543210","full_name":"…","email":"…","courses":["slug-a","slug-b"]}, …]
-- Returns one result row per input row.
create or replace function public.admin_import_students(p_rows jsonb)
returns table (row_no integer, phone text, outcome text, detail text)
language plpgsql security definer set search_path = '' as $$
declare r jsonb; i integer := 0; v_phone text; v_digits text; v_user uuid; v_ids uuid[]; v_missing text[];
        v_name text; v_email text;
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 2000 then
    raise exception 'Send an array of at most 2000 rows';
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    i := i + 1;
    v_digits := regexp_replace(coalesce(r ->> 'phone', ''), '\D', '', 'g');
    if length(v_digits) = 12 and v_digits like '91%' then v_digits := substr(v_digits, 3); end if;
    if length(v_digits) = 11 and v_digits like '0%' then v_digits := substr(v_digits, 2); end if;
    v_phone := '+91' || v_digits;
    if v_phone !~ '^\+91[6-9][0-9]{9}$' then
      row_no := i; phone := r ->> 'phone'; outcome := 'error'; detail := 'Invalid Indian mobile number';
      return next; continue;
    end if;
    v_name := left(trim(coalesce(r ->> 'full_name', '')), 100);
    v_email := nullif(trim(coalesce(r ->> 'email', '')), '');
    if v_email is not null and v_email !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then v_email := null; end if;

    select coalesce(array_agg(c.id), '{}') into v_ids from public.courses c
     where c.slug in (select lower(trim(x)) from jsonb_array_elements_text(coalesce(r -> 'courses', '[]')) x);
    select coalesce(array_agg(x), '{}') into v_missing
      from jsonb_array_elements_text(coalesce(r -> 'courses', '[]')) x
     where trim(x) <> '' and not exists (select 1 from public.courses c where c.slug = lower(trim(x)));

    select p.id into v_user from public.profiles p where p.phone = v_phone;
    if found then
      update public.profiles p set full_name = case when p.full_name = '' then v_name else p.full_name end,
                                   email = coalesce(p.email, v_email)
       where p.id = v_user;
      perform public.grant_enrollment(v_user, c, 'csv_import', auth.uid()) from unnest(v_ids) c;
      outcome := 'enrolled_existing';
    else
      insert into public.student_invites as s (phone, full_name, email, course_ids, invited_by)
      values (v_phone, v_name, v_email, v_ids, auth.uid())
      on conflict on constraint student_invites_pkey do update
        set full_name = excluded.full_name, email = excluded.email,
            course_ids = (select array_agg(distinct u) from unnest(s.course_ids || excluded.course_ids) u),
            invited_by = excluded.invited_by
        where s.claimed_by is null;
      outcome := 'invited';
    end if;
    row_no := i; phone := v_phone;
    detail := case when cardinality(v_missing) > 0 then 'Unknown course slugs: ' || array_to_string(v_missing, ', ')
                   else cardinality(v_ids) || ' course(s)' end;
    return next;
  end loop;
end $$;

-- ───────── Dashboard ─────────
create or replace function public.admin_dashboard_stats()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return jsonb_build_object(
    'students',            (select count(*) from public.profiles p where not exists (select 1 from public.admin_users a where a.user_id = p.id)),
    'new_students_7d',     (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'active_enrollments',  (select count(*) from public.enrollments where status = 'active'),
    'pending_payments',    (select count(*) from public.purchase_requests where status = 'pending'),
    'revenue_30d',         (select coalesce(sum(amount_inr), 0) from public.purchase_requests
                             where status = 'approved' and reviewed_at > now() - interval '30 days'),
    'published_courses',   (select count(*) from public.courses where is_published),
    'lessons',             (select count(*) from public.lessons),
    'open_reports',        (select count(*) from public.content_reports where status = 'open'),
    'upcoming_workshops',  (select count(*) from public.workshops where starts_at > now()),
    'posts_7d',            (select count(*) from public.community_posts where created_at > now() - interval '7 days'),
    'messages_7d',         (select count(*) from public.messages where created_at > now() - interval '7 days'),
    'pending_invites',     (select count(*) from public.student_invites where claimed_by is null));
end $$;

-- ───────── Protected fields, admin only ─────────
create or replace function public.admin_course_lessons(p_course_id uuid)
returns table (id uuid, topic_id uuid, title text, description text, vimeo_video_id text, vimeo_hash text,
               duration_seconds integer, is_preview boolean, sort_order integer, is_published boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query select l.id, l.topic_id, l.title, l.description, l.vimeo_video_id, l.vimeo_hash,
                      l.duration_seconds, l.is_preview, l.sort_order, l.is_published
                 from public.lessons l where l.course_id = p_course_id order by l.sort_order, l.created_at;
end $$;

create or replace function public.admin_list_workshops()
returns table (id uuid, title text, description text, host_name text, cover_url text, starts_at timestamptz,
               ends_at timestamptz, access public.workshop_access, course_id uuid, meeting_url text,
               meeting_id text, meeting_passcode text, join_opens_minutes_before integer, is_published boolean,
               attendee_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query select w.id, w.title, w.description, w.host_name, w.cover_url, w.starts_at, w.ends_at, w.access,
                      w.course_id, w.meeting_url, w.meeting_id, w.meeting_passcode, w.join_opens_minutes_before,
                      w.is_published, (select count(*) from public.workshop_attendance a where a.workshop_id = w.id)
                 from public.workshops w order by w.starts_at desc;
end $$;

create or replace function public.admin_get_student(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return (select jsonb_build_object(
    'profile', to_jsonb(p) - 'updated_at',
    'is_admin', exists (select 1 from public.admin_users a where a.user_id = p.id),
    'enrollments', coalesce((select jsonb_agg(jsonb_build_object(
        'course_id', e.course_id, 'course_title', c.title, 'status', e.status, 'source', e.source,
        'starts_at', e.starts_at, 'expires_at', e.expires_at,
        'completed', (select count(*) from public.lesson_progress lp where lp.user_id = p.id and lp.course_id = e.course_id and lp.completed),
        'total', (select count(*) from public.lessons l where l.course_id = e.course_id and l.is_published),
        'last_watched_at', (select max(lp.last_watched_at) from public.lesson_progress lp where lp.user_id = p.id and lp.course_id = e.course_id))
        order by e.created_at desc)
      from public.enrollments e join public.courses c on c.id = e.course_id where e.user_id = p.id), '[]'),
    'purchases', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'course_title', c.title, 'status', r.status,
        'amount_inr', r.amount_inr, 'provider_ref', r.provider_ref, 'created_at', r.created_at) order by r.created_at desc)
      from public.purchase_requests r join public.courses c on c.id = r.course_id where r.user_id = p.id), '[]'),
    'workshops_attended', (select count(*) from public.workshop_attendance a where a.user_id = p.id))
  from public.profiles p where p.id = p_user_id);
end $$;

-- ───────── Progress report ─────────
create or replace function public.admin_progress_report(p_course_id uuid)
returns table (user_id uuid, full_name text, phone text, enrollment_status public.enrollment_status,
               enrolled_at timestamptz, completed_lessons bigint, total_lessons bigint, percent numeric,
               last_watched_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_total bigint;
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  select count(*) into v_total from public.lessons l where l.course_id = p_course_id and l.is_published;
  return query
    select p.id, p.full_name, p.phone, e.status, e.starts_at,
           count(lp.lesson_id) filter (where lp.completed), v_total,
           case when v_total = 0 then 0
                else round(100.0 * count(lp.lesson_id) filter (where lp.completed) / v_total, 1) end,
           max(lp.last_watched_at)
      from public.enrollments e
      join public.profiles p on p.id = e.user_id
      left join public.lesson_progress lp on lp.user_id = e.user_id and lp.course_id = e.course_id
     where e.course_id = p_course_id
     group by p.id, p.full_name, p.phone, e.status, e.starts_at
     order by 8 desc, p.full_name;
end $$;

-- ───────── Moderation queue ─────────
create or replace function public.admin_list_reports(p_status public.report_status default 'open')
returns table (id uuid, created_at timestamptz, status public.report_status, target_type public.report_target,
               target_id uuid, reason text, reporter_name text, target_author_id uuid, target_author_name text,
               target_preview text, target_status text, report_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query
    select r.id, r.created_at, r.status, r.target_type, r.target_id, r.reason, rp.full_name,
           coalesce(cp.author_id, pc.author_id, m.sender_id, tu.id),
           coalesce(ca.full_name, pa.full_name, ma.full_name, tu.full_name),
           left(coalesce(cp.body, pc.body, m.body, case when m.image_path is not null then '[image]' end,
                         case when tu.id is not null then 'User profile' end), 300),
           coalesce(cp.status::text, pc.status::text, m.status::text,
                    case when tu.is_blocked then 'blocked' when tu.id is not null then 'active' end),
           count(*) over (partition by r.target_type, r.target_id)
      from public.content_reports r
      join public.profiles rp on rp.id = r.reporter_id
      left join public.community_posts cp on r.target_type = 'post' and cp.id = r.target_id
      left join public.profiles ca on ca.id = cp.author_id
      left join public.post_comments pc on r.target_type = 'comment' and pc.id = r.target_id
      left join public.profiles pa on pa.id = pc.author_id
      left join public.messages m on r.target_type = 'message' and m.id = r.target_id
      left join public.profiles ma on ma.id = m.sender_id
      left join public.profiles tu on r.target_type = 'user' and tu.id = r.target_id
     where r.status = p_status
     order by r.created_at desc
     limit 500;
end $$;

create or replace function public.admin_dismiss_report(p_report_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  update public.content_reports set status = 'dismissed', reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_report_id and status = 'open';
end $$;

-- ───────── Notification broadcast ─────────
-- p_audience: 'all' (every active student), 'course' (active enrollments of p_course_id), 'user' (p_user_id)
create or replace function public.admin_send_notification(
  p_audience text, p_title text, p_body text default null,
  p_course_id uuid default null, p_user_id uuid default null)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_count integer;
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Title is required'; end if;
  insert into public.notifications (user_id, type, title, body, data)
  select u, 'admin', left(trim(p_title), 200), nullif(trim(p_body), ''),
         case when p_course_id is not null then jsonb_build_object('course_id', p_course_id) else '{}'::jsonb end
    from (
      select p.id u from public.profiles p where p_audience = 'all' and not p.is_blocked
      union
      select e.user_id from public.enrollments e
        where p_audience = 'course' and e.course_id = p_course_id and e.status = 'active'
      union
      select p_user_id where p_audience = 'user' and p_user_id is not null
    ) t;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

-- ───────── Messages moderation feed ─────────
create or replace function public.admin_recent_messages(p_search text default null, p_limit integer default 100)
returns table (id uuid, created_at timestamptz, conversation_id uuid, conversation_type public.conversation_type,
               sender_id uuid, sender_name text, body text, image_path text, status public.content_status,
               report_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query
    select m.id, m.created_at, m.conversation_id, c.type, m.sender_id, p.full_name, m.body, m.image_path, m.status,
           (select count(*) from public.content_reports r where r.target_type = 'message' and r.target_id = m.id)
      from public.messages m
      join public.conversations c on c.id = m.conversation_id
      join public.profiles p on p.id = m.sender_id
     where p_search is null or m.body ilike '%' || p_search || '%' or p.full_name ilike '%' || p_search || '%'
     order by m.created_at desc
     limit least(greatest(p_limit, 1), 500);
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.admin_import_students(jsonb)', 'public.admin_dashboard_stats()', 'public.admin_course_lessons(uuid)',
    'public.admin_list_workshops()', 'public.admin_get_student(uuid)', 'public.admin_progress_report(uuid)',
    'public.admin_list_reports(public.report_status)', 'public.admin_dismiss_report(uuid)',
    'public.admin_send_notification(text, text, text, uuid, uuid)', 'public.admin_recent_messages(text, integer)']
  loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- ───────── Public media bucket (thumbnails, covers, announcement images) ─────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('course-media', 'course-media', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
drop policy if exists media_read on storage.objects;
drop policy if exists media_admin on storage.objects;
create policy media_read on storage.objects for select using (bucket_id = 'course-media');
create policy media_admin on storage.objects for all to authenticated
  using (bucket_id = 'course-media' and public.is_admin())
  with check (bucket_id = 'course-media' and public.is_admin());
