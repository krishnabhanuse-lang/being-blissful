-- BEING BLISSFUL™ — access helpers, triggers and secure RPCs.
-- All functions use an empty search_path and fully qualified names.

-- ───────── Access helpers (used by RLS) ─────────
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid());
$$;

create or replace function public.is_super_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid() and role = 'super_admin');
$$;

create or replace function public.is_active_user() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and not is_blocked);
$$;

create or replace function public.has_course_access(p_course_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin()
      or exists (select 1 from public.courses c
                 where c.id = p_course_id and c.is_free and c.is_published)
      or exists (select 1 from public.enrollments e
                 join public.profiles p on p.id = e.user_id and not p.is_blocked
                 where e.user_id = auth.uid() and e.course_id = p_course_id
                   and e.status = 'active' and e.starts_at <= now()
                   and (e.expires_at is null or e.expires_at > now()));
$$;

create or replace function public.has_any_enrollment() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.enrollments e
                 where e.user_id = auth.uid() and e.status = 'active'
                   and (e.expires_at is null or e.expires_at > now()));
$$;

create or replace function public.is_conversation_member(p_conversation_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.conversation_members
                 where conversation_id = p_conversation_id and user_id = auth.uid());
$$;

create or replace function public.is_blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_blocks
                 where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a));
$$;

-- Workshop visibility of private join details
create or replace function public.can_join_workshop(p_workshop_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (
    select 1 from public.workshops w
    where w.id = p_workshop_id and w.is_published and public.is_active_user()
      and case w.access
            when 'all_registered' then true
            when 'any_enrolled'   then public.has_any_enrollment()
            when 'course'         then public.has_course_access(w.course_id)
          end);
$$;

-- ───────── Profile bootstrap ─────────
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, phone, email, full_name)
  values (new.id,
          case when new.phone is null or new.phone = '' then null
               when new.phone like '+%' then new.phone else '+' || new.phone end,
          nullif(new.email, ''),
          coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users for each row execute function public.handle_new_user();

-- Own profile including private columns (phone, email are hidden from other students)
create or replace function public.get_my_profile()
returns table (id uuid, full_name text, phone text, email text, avatar_url text, bio text,
               onboarded boolean, is_blocked boolean, is_admin boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name, p.phone, p.email, p.avatar_url, p.bio, p.onboarded, p.is_blocked,
         public.is_admin()
  from public.profiles p where p.id = auth.uid();
$$;

-- ───────── LMS triggers ─────────
create or replace function public.lessons_set_course() returns trigger
language plpgsql set search_path = '' as $$
begin
  select m.course_id into new.course_id
  from public.topics t join public.modules m on m.id = t.module_id
  where t.id = new.topic_id;
  if new.is_published and new.published_at is null then new.published_at := now(); end if;
  return new;
end $$;
create trigger lessons_set_course before insert or update of topic_id, is_published on public.lessons
  for each row execute function public.lessons_set_course();

-- Notify enrolled students when a lesson is published
create or replace function public.notify_new_lesson() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.is_published and (tg_op = 'INSERT' or not old.is_published) then
    insert into public.notifications (user_id, type, title, body, data)
    select e.user_id, 'new_lesson', 'New lesson: ' || new.title, c.title,
           jsonb_build_object('course_id', new.course_id, 'lesson_id', new.id)
    from public.enrollments e join public.courses c on c.id = e.course_id
    where e.course_id = new.course_id and e.status = 'active' and c.is_published;
  end if;
  return new;
end $$;
create trigger lessons_notify after insert or update of is_published on public.lessons
  for each row execute function public.notify_new_lesson();

-- ───────── Purchases & enrollment ─────────
create or replace function public.purchase_requests_before_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record;
begin
  select * into c from public.courses where id = new.course_id;
  if not found or not c.is_published then raise exception 'Course not available'; end if;
  if c.is_free then raise exception 'This course is free'; end if;
  if exists (select 1 from public.enrollments e where e.user_id = new.user_id
             and e.course_id = new.course_id and e.status = 'active'
             and (e.expires_at is null or e.expires_at > now())) then
    raise exception 'Already enrolled';
  end if;
  new.amount_inr := c.price_inr;       -- price always comes from the server
  new.status := 'pending';
  new.reviewed_by := null; new.reviewed_at := null; new.admin_note := null;
  return new;
end $$;
create trigger purchase_requests_before_insert before insert on public.purchase_requests
  for each row execute function public.purchase_requests_before_insert();

-- Core grant used by manual approval, admin grants, CSV import, free enrollment
-- and (later) the Razorpay webhook. Not callable by clients.
create or replace function public.grant_enrollment(
  p_user_id uuid, p_course_id uuid, p_source public.enrollment_source,
  p_granted_by uuid default null, p_purchase_request_id uuid default null,
  p_expires_at timestamptz default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_course record; v_expires timestamptz;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then raise exception 'Course not found'; end if;
  v_expires := coalesce(p_expires_at,
                        case when v_course.access_days is not null
                             then now() + make_interval(days => v_course.access_days) end);
  insert into public.enrollments as e (user_id, course_id, status, source, purchase_request_id,
                                       granted_by, starts_at, expires_at)
  values (p_user_id, p_course_id, 'active', p_source, p_purchase_request_id, p_granted_by, now(), v_expires)
  on conflict (user_id, course_id) do update
    set status = 'active', source = excluded.source,
        purchase_request_id = excluded.purchase_request_id, granted_by = excluded.granted_by,
        starts_at = now(), expires_at = excluded.expires_at, revoked_at = null, revoked_by = null
  returning e.id into v_id;

  insert into public.notifications (user_id, type, title, body, data)
  values (p_user_id, 'enrollment', 'You''re enrolled!',
          'You now have access to ' || v_course.title,
          jsonb_build_object('course_id', p_course_id));
  return v_id;
end $$;
revoke execute on function public.grant_enrollment from public;

create or replace function public.approve_purchase_request(p_request_id uuid, p_note text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  select * into r from public.purchase_requests where id = p_request_id for update;
  if not found then raise exception 'Request not found'; end if;
  if r.status <> 'pending' then raise exception 'Request is already %', r.status; end if;
  update public.purchase_requests
     set status = 'approved', admin_note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_request_id;
  return public.grant_enrollment(r.user_id, r.course_id, 'purchase', auth.uid(), r.id);
end $$;

create or replace function public.reject_purchase_request(p_request_id uuid, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  update public.purchase_requests
     set status = 'rejected', admin_note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_request_id and status = 'pending'
   returning * into r;
  if not found then raise exception 'No pending request with that id'; end if;
  insert into public.notifications (user_id, type, title, body, data)
  values (r.user_id, 'purchase_update', 'Payment could not be verified',
          coalesce(p_note, 'Please contact support.'),
          jsonb_build_object('course_id', r.course_id, 'purchase_request_id', r.id));
end $$;

create or replace function public.cancel_purchase_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.purchase_requests set status = 'cancelled'
   where id = p_request_id and user_id = auth.uid() and status = 'pending';
  if not found then raise exception 'No pending request with that id'; end if;
end $$;

create or replace function public.admin_grant_course_access(
  p_user_id uuid, p_course_id uuid, p_expires_at timestamptz default null)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return public.grant_enrollment(p_user_id, p_course_id, 'admin_grant', auth.uid(), null, p_expires_at);
end $$;

create or replace function public.admin_revoke_course_access(p_user_id uuid, p_course_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  update public.enrollments set status = 'revoked', revoked_at = now(), revoked_by = auth.uid()
   where user_id = p_user_id and course_id = p_course_id and status = 'active';
  if not found then raise exception 'No active enrollment'; end if;
end $$;

create or replace function public.enroll_free_course(p_course_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_active_user() then raise exception 'Not authorized' using errcode = '42501'; end if;
  if not exists (select 1 from public.courses where id = p_course_id and is_free and is_published) then
    raise exception 'Course is not free';
  end if;
  return public.grant_enrollment(auth.uid(), p_course_id, 'free');
end $$;

-- ───────── Lesson playback & progress ─────────
-- Returns Vimeo identifiers only after an enrollment check. Never returns download links.
create or replace function public.get_lesson_playback(p_lesson_id uuid)
returns table (lesson_id uuid, vimeo_video_id text, vimeo_hash text, position_seconds integer, completed boolean)
language plpgsql stable security definer set search_path = '' as $$
declare l record;
begin
  select * into l from public.lessons where id = p_lesson_id;
  if not found then raise exception 'Lesson not found'; end if;
  if not public.is_admin() then
    if not public.is_active_user() then raise exception 'Not authorized' using errcode = '42501'; end if;
    if not l.is_published or not exists (select 1 from public.courses where id = l.course_id and is_published) then
      raise exception 'Lesson not available';
    end if;
    if not (l.is_preview or public.has_course_access(l.course_id)) then
      raise exception 'Course locked' using errcode = '42501';
    end if;
  end if;
  return query
    select l.id, l.vimeo_video_id, l.vimeo_hash,
           coalesce(p.position_seconds, 0), coalesce(p.completed, false)
    from (select 1) x
    left join public.lesson_progress p on p.user_id = auth.uid() and p.lesson_id = l.id;
end $$;

create or replace function public.save_lesson_progress(
  p_lesson_id uuid, p_position_seconds integer, p_completed boolean default null)
returns void language plpgsql security definer set search_path = '' as $$
declare l record;
begin
  select id, course_id, is_preview into l from public.lessons where id = p_lesson_id and is_published;
  if not found then raise exception 'Lesson not found'; end if;
  if not public.is_active_user() or not (l.is_preview or public.has_course_access(l.course_id)) then
    raise exception 'Not authorized' using errcode = '42501';
  end if;
  insert into public.lesson_progress as lp (user_id, lesson_id, course_id, position_seconds, completed, completed_at)
  values (auth.uid(), l.id, l.course_id, greatest(p_position_seconds, 0), coalesce(p_completed, false),
          case when p_completed then now() end)
  on conflict (user_id, lesson_id) do update
    set position_seconds = greatest(excluded.position_seconds, 0),
        completed = coalesce(p_completed, lp.completed),
        completed_at = case when p_completed is true and not lp.completed then now()
                            when p_completed is false then null else lp.completed_at end,
        last_watched_at = now();
end $$;

-- Per-course progress for the signed-in student
create or replace function public.get_my_course_progress()
returns table (course_id uuid, total_lessons bigint, completed_lessons bigint,
               last_lesson_id uuid, last_watched_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.id,
         (select count(*) from public.lessons l where l.course_id = c.id and l.is_published),
         (select count(*) from public.lesson_progress p join public.lessons l on l.id = p.lesson_id
           where p.user_id = auth.uid() and p.course_id = c.id and p.completed and l.is_published),
         (select p.lesson_id from public.lesson_progress p where p.user_id = auth.uid() and p.course_id = c.id
           order by p.last_watched_at desc limit 1),
         (select max(p.last_watched_at) from public.lesson_progress p where p.user_id = auth.uid() and p.course_id = c.id)
  from public.courses c
  where c.is_published and exists (select 1 from public.enrollments e
                                   where e.user_id = auth.uid() and e.course_id = c.id);
$$;

-- ───────── Community triggers ─────────
create or replace function public.community_posts_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    new.is_announcement := false; new.is_pinned := false;
    if tg_op = 'INSERT' then new.status := 'published';
    elsif new.status <> old.status and new.status <> 'removed' then
      raise exception 'Only admins can change post status';
    end if;
  end if;
  if tg_op = 'INSERT' then new.like_count := 0; new.comment_count := 0;
  elsif current_setting('app.counter_update', true) is distinct from 'on' then
    new.like_count := old.like_count; new.comment_count := old.comment_count;
  end if;
  return new;
end $$;
create trigger community_posts_guard before insert or update on public.community_posts
  for each row execute function public.community_posts_guard();

create or replace function public.post_comments_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare parent record;
begin
  if new.parent_id is not null then
    select post_id, parent_id into parent from public.post_comments where id = new.parent_id;
    if parent.post_id <> new.post_id then raise exception 'Reply must belong to the same post'; end if;
    if parent.parent_id is not null then new.parent_id := parent.parent_id; end if;  -- keep replies one level deep
  end if;
  if not public.is_admin() then new.status := 'published'; end if;
  return new;
end $$;
create trigger post_comments_guard before insert on public.post_comments
  for each row execute function public.post_comments_guard();

create or replace function public.bump_post_counters() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_post uuid := coalesce(new.post_id, old.post_id);
begin
  perform set_config('app.counter_update', 'on', true);
  update public.community_posts p set
    like_count = (select count(*) from public.post_likes where post_id = v_post),
    comment_count = (select count(*) from public.post_comments where post_id = v_post and status = 'published')
  where p.id = v_post;
  perform set_config('app.counter_update', 'off', true);
  return null;
end $$;
create trigger post_likes_count after insert or delete on public.post_likes
  for each row execute function public.bump_post_counters();
create trigger post_comments_count after insert or delete or update of status on public.post_comments
  for each row execute function public.bump_post_counters();

-- Announcements: fan out an in-app notification to every active student
create or replace function public.notify_announcement() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.is_published then
    insert into public.notifications (user_id, type, title, body, data)
    select p.id, 'announcement', new.title, left(new.body, 200), jsonb_build_object('announcement_id', new.id)
    from public.profiles p where not p.is_blocked;
  end if;
  return new;
end $$;
create trigger announcements_notify after insert on public.announcements
  for each row execute function public.notify_announcement();

-- ───────── Messaging ─────────
create or replace function public.start_direct_conversation(p_other_user uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_key text; v_id uuid; v_me uuid := auth.uid();
begin
  if not public.is_active_user() then raise exception 'Not authorized' using errcode = '42501'; end if;
  if p_other_user = v_me then raise exception 'Cannot message yourself'; end if;
  if not exists (select 1 from public.profiles where id = p_other_user and not is_blocked) then
    raise exception 'User not found';
  end if;
  if public.is_blocked_between(v_me, p_other_user) then raise exception 'Messaging unavailable'; end if;
  v_key := least(v_me::text, p_other_user::text) || ':' || greatest(v_me::text, p_other_user::text);
  select id into v_id from public.conversations where direct_key = v_key;
  if v_id is null then
    insert into public.conversations (type, direct_key, created_by) values ('direct', v_key, v_me)
    on conflict (direct_key) do nothing returning id into v_id;
    if v_id is null then select id into v_id from public.conversations where direct_key = v_key; end if;
    insert into public.conversation_members (conversation_id, user_id)
    values (v_id, v_me), (v_id, p_other_user) on conflict do nothing;
  end if;
  return v_id;
end $$;

-- Student ↔ admin support chat (one per student; all admins are members)
create or replace function public.start_support_conversation()
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_me uuid := auth.uid();
begin
  if not public.is_active_user() then raise exception 'Not authorized' using errcode = '42501'; end if;
  select c.id into v_id from public.conversations c
   where c.type = 'admin_support' and c.created_by = v_me limit 1;
  if v_id is null then
    insert into public.conversations (type, title, created_by)
    values ('admin_support', 'BEING BLISSFUL™ Support', v_me) returning id into v_id;
    insert into public.conversation_members (conversation_id, user_id) values (v_id, v_me);
    insert into public.conversation_members (conversation_id, user_id, is_moderator)
    select v_id, a.user_id, true from public.admin_users a on conflict do nothing;
  end if;
  return v_id;
end $$;

create or replace function public.messages_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record;
begin
  if public.is_admin() then return new; end if;
  select * into c from public.conversations where id = new.conversation_id;
  if c.type = 'direct' and exists (
      select 1 from public.conversation_members m
      where m.conversation_id = c.id and m.user_id <> new.sender_id
        and public.is_blocked_between(new.sender_id, m.user_id)) then
    raise exception 'Messaging unavailable';
  end if;
  new.status := 'published';
  return new;
end $$;
create trigger messages_guard before insert on public.messages
  for each row execute function public.messages_guard();

create or replace function public.messages_after_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.conversations set last_message_at = new.created_at where id = new.conversation_id;
  update public.conversation_members set last_read_at = new.created_at
   where conversation_id = new.conversation_id and user_id = new.sender_id;
  return null;
end $$;
create trigger messages_after_insert after insert on public.messages
  for each row execute function public.messages_after_insert();

create or replace function public.mark_conversation_read(p_conversation_id uuid)
returns void language sql security definer set search_path = '' as $$
  update public.conversation_members set last_read_at = now()
   where conversation_id = p_conversation_id and user_id = auth.uid();
$$;

create or replace function public.get_my_unread_counts()
returns table (conversation_id uuid, unread bigint)
language sql stable security definer set search_path = '' as $$
  select m.conversation_id, count(msg.id)
  from public.conversation_members m
  join public.messages msg on msg.conversation_id = m.conversation_id
   and msg.created_at > m.last_read_at and msg.sender_id <> m.user_id and msg.status = 'published'
   and not exists (select 1 from public.user_blocks b where b.blocker_id = m.user_id and b.blocked_id = msg.sender_id)
  where m.user_id = auth.uid() and not m.muted
  group by m.conversation_id;
$$;

-- ───────── Workshops ─────────
create or replace function public.get_workshop_join(p_workshop_id uuid)
returns table (meeting_url text, meeting_id text, meeting_passcode text)
language plpgsql security definer set search_path = '' as $$
declare w record;
begin
  if not public.can_join_workshop(p_workshop_id) then
    raise exception 'Not authorized' using errcode = '42501';
  end if;
  select * into w from public.workshops where id = p_workshop_id;
  if not public.is_admin() then
    if now() < w.starts_at - make_interval(mins => w.join_opens_minutes_before) then
      raise exception 'Workshop has not opened yet';
    end if;
    if now() > w.ends_at then raise exception 'Workshop has ended'; end if;
    insert into public.workshop_attendance as a (workshop_id, user_id) values (w.id, auth.uid())
    on conflict (workshop_id, user_id) do update set join_count = a.join_count + 1;
  end if;
  return query select w.meeting_url, w.meeting_id, w.meeting_passcode;
end $$;

-- ───────── Reports ─────────
create or replace function public.admin_moderate(
  p_target public.report_target, p_target_id uuid, p_status public.content_status)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  case p_target
    when 'post'    then update public.community_posts set status = p_status where id = p_target_id;
    when 'comment' then update public.post_comments   set status = p_status where id = p_target_id;
    when 'message' then update public.messages        set status = p_status where id = p_target_id;
    when 'user'    then update public.profiles set is_blocked = (p_status <> 'published') where id = p_target_id;
  end case;
  update public.content_reports set status = 'actioned', reviewed_by = auth.uid(), reviewed_at = now()
   where target_type = p_target and target_id = p_target_id and status = 'open';
end $$;
