-- BEING BLISSFUL™: complete database setup. Paste into Supabase → SQL Editor → Run (once).

-- ===== migrations/20261208000001_schema.sql =====
-- BEING BLISSFUL™ — core schema
-- Hierarchy: courses → modules → topics → lessons
create extension if not exists pgcrypto;

-- ───────── Enums ─────────
create type public.admin_role          as enum ('super_admin', 'admin', 'moderator');
create type public.enrollment_status   as enum ('active', 'revoked', 'expired');
create type public.enrollment_source   as enum ('purchase', 'admin_grant', 'free', 'csv_import');
create type public.purchase_status     as enum ('pending', 'approved', 'rejected', 'cancelled');
create type public.payment_provider    as enum ('manual', 'razorpay');
create type public.content_status      as enum ('published', 'hidden', 'removed');
create type public.report_target       as enum ('post', 'comment', 'message', 'user');
create type public.report_status       as enum ('open', 'actioned', 'dismissed');
create type public.conversation_type   as enum ('direct', 'admin_support', 'community');
create type public.workshop_access     as enum ('all_registered', 'any_enrolled', 'course');
create type public.notification_type   as enum (
  'enrollment', 'purchase_update', 'new_lesson', 'workshop', 'announcement', 'message', 'admin');

-- ───────── Utility ─────────
create or replace function public.set_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;

-- ───────── Users ─────────
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null default '' check (char_length(full_name) <= 100),
  phone       text unique check (phone is null or phone ~ '^\+91[6-9][0-9]{9}$'),
  email       text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  avatar_url  text,
  bio         text check (char_length(bio) <= 500),
  is_blocked  boolean not null default false,          -- platform-wide suspension by admin
  onboarded   boolean not null default false,          -- registration form completed
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index profiles_full_name_idx on public.profiles using btree (lower(full_name));

create table public.admin_users (
  user_id     uuid primary key references public.profiles (id) on delete cascade,
  role        public.admin_role not null default 'admin',
  created_by  uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now()
);

create table public.device_tokens (
  token       text primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  platform    text not null default 'android' check (platform in ('android', 'ios', 'web')),
  updated_at  timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);

-- ───────── LMS ─────────
create table public.courses (
  id                    uuid primary key default gen_random_uuid(),
  slug                  text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  title                 text not null check (char_length(title) between 1 and 200),
  subtitle              text,
  description           text,
  thumbnail_url         text,
  price_inr             numeric(10, 2) not null default 0 check (price_inr >= 0),
  is_free               boolean not null default false,
  payment_instructions  text,                       -- UPI ID / bank details shown before purchase
  access_days           integer check (access_days is null or access_days > 0), -- null = lifetime
  is_published          boolean not null default false,
  sort_order            integer not null default 0,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);
create index courses_published_idx on public.courses (is_published, sort_order);

create table public.modules (
  id            uuid primary key default gen_random_uuid(),
  course_id     uuid not null references public.courses (id) on delete cascade,
  title         text not null check (char_length(title) between 1 and 200),
  description   text,
  sort_order    integer not null default 0,
  is_published  boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index modules_course_idx on public.modules (course_id, sort_order);

create table public.topics (
  id            uuid primary key default gen_random_uuid(),
  module_id     uuid not null references public.modules (id) on delete cascade,
  title         text not null check (char_length(title) between 1 and 200),
  sort_order    integer not null default 0,
  is_published  boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index topics_module_idx on public.topics (module_id, sort_order);

create table public.lessons (
  id                uuid primary key default gen_random_uuid(),
  topic_id          uuid not null references public.topics (id) on delete cascade,
  course_id         uuid not null references public.courses (id) on delete cascade, -- set by trigger
  title             text not null check (char_length(title) between 1 and 200),
  description       text,
  -- Protected columns: never readable by students directly (see column grants).
  vimeo_video_id    text check (vimeo_video_id is null or vimeo_video_id ~ '^[0-9]+$'),
  vimeo_hash        text,                       -- privacy hash for unlisted videos
  duration_seconds  integer check (duration_seconds is null or duration_seconds >= 0),
  is_preview        boolean not null default false,   -- free preview lesson
  sort_order        integer not null default 0,
  is_published      boolean not null default true,
  published_at      timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create index lessons_topic_idx  on public.lessons (topic_id, sort_order);
create index lessons_course_idx on public.lessons (course_id);

create table public.lesson_resources (
  id            uuid primary key default gen_random_uuid(),
  lesson_id     uuid not null references public.lessons (id) on delete cascade,
  title         text not null,
  storage_path  text not null unique,           -- object name in the course-resources bucket
  mime_type     text not null default 'application/pdf',
  size_bytes    bigint check (size_bytes is null or size_bytes >= 0),
  sort_order    integer not null default 0,
  created_at    timestamptz not null default now()
);
create index lesson_resources_lesson_idx on public.lesson_resources (lesson_id, sort_order);

-- ───────── Purchases & enrollment ─────────
create table public.purchase_requests (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles (id) on delete cascade,
  course_id     uuid not null references public.courses (id) on delete restrict,
  amount_inr    numeric(10, 2) not null check (amount_inr >= 0),  -- copied from course by trigger
  provider      public.payment_provider not null default 'manual',
  provider_ref  text check (char_length(provider_ref) <= 100), -- UTR / transaction id / Razorpay payment id
  proof_path    text,                                          -- object in payment-proofs bucket
  status        public.purchase_status not null default 'pending',
  student_note  text check (char_length(student_note) <= 1000),
  admin_note    text,
  reviewed_by   uuid references public.profiles (id) on delete set null,
  reviewed_at   timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint manual_needs_reference check (provider <> 'manual' or provider_ref is not null or proof_path is not null)
);
create unique index purchase_one_pending_idx on public.purchase_requests (user_id, course_id) where status = 'pending';
create index purchase_status_idx on public.purchase_requests (status, created_at desc);
create unique index purchase_provider_ref_idx on public.purchase_requests (provider, provider_ref)
  where provider_ref is not null and status <> 'rejected';

create table public.enrollments (
  id                   uuid primary key default gen_random_uuid(),
  user_id              uuid not null references public.profiles (id) on delete cascade,
  course_id            uuid not null references public.courses (id) on delete cascade,
  status               public.enrollment_status not null default 'active',
  source               public.enrollment_source not null,
  purchase_request_id  uuid references public.purchase_requests (id) on delete set null,
  granted_by           uuid references public.profiles (id) on delete set null,
  starts_at            timestamptz not null default now(),
  expires_at           timestamptz,
  revoked_at           timestamptz,
  revoked_by           uuid references public.profiles (id) on delete set null,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  unique (user_id, course_id),
  check (expires_at is null or expires_at > starts_at)
);
create index enrollments_course_idx on public.enrollments (course_id, status);

create table public.lesson_progress (
  user_id           uuid not null references public.profiles (id) on delete cascade,
  lesson_id         uuid not null references public.lessons (id) on delete cascade,
  course_id         uuid not null references public.courses (id) on delete cascade,
  position_seconds  integer not null default 0 check (position_seconds >= 0),
  completed         boolean not null default false,
  completed_at      timestamptz,
  last_watched_at   timestamptz not null default now(),
  primary key (user_id, lesson_id)
);
create index lesson_progress_resume_idx on public.lesson_progress (user_id, course_id, last_watched_at desc);

-- ───────── Community ─────────
create table public.community_posts (
  id               uuid primary key default gen_random_uuid(),
  author_id        uuid not null references public.profiles (id) on delete cascade,
  body             text not null default '' check (char_length(body) <= 5000),
  image_paths      text[] not null default '{}' check (cardinality(image_paths) <= 6),
  is_announcement  boolean not null default false,
  is_pinned        boolean not null default false,
  status           public.content_status not null default 'published',
  like_count       integer not null default 0,
  comment_count    integer not null default 0,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (char_length(body) > 0 or cardinality(image_paths) > 0)
);
create index community_posts_feed_idx on public.community_posts (status, is_pinned desc, created_at desc);
create index community_posts_author_idx on public.community_posts (author_id, created_at desc);

create table public.post_comments (
  id          uuid primary key default gen_random_uuid(),
  post_id     uuid not null references public.community_posts (id) on delete cascade,
  author_id   uuid not null references public.profiles (id) on delete cascade,
  parent_id   uuid references public.post_comments (id) on delete cascade,   -- reply to a comment
  body        text not null check (char_length(body) between 1 and 2000),
  status      public.content_status not null default 'published',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index post_comments_post_idx on public.post_comments (post_id, created_at);
create index post_comments_parent_idx on public.post_comments (parent_id);

create table public.post_likes (
  post_id     uuid not null references public.community_posts (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index post_likes_user_idx on public.post_likes (user_id);

create table public.content_reports (
  id           uuid primary key default gen_random_uuid(),
  reporter_id  uuid not null references public.profiles (id) on delete cascade,
  target_type  public.report_target not null,
  target_id    uuid not null,
  reason       text not null check (char_length(reason) between 1 and 1000),
  status       public.report_status not null default 'open',
  reviewed_by  uuid references public.profiles (id) on delete set null,
  reviewed_at  timestamptz,
  created_at   timestamptz not null default now(),
  unique (reporter_id, target_type, target_id)
);
create index content_reports_open_idx on public.content_reports (status, created_at desc);

create table public.announcements (
  id            uuid primary key default gen_random_uuid(),
  title         text not null check (char_length(title) between 1 and 200),
  body          text not null,
  image_url     text,
  is_published  boolean not null default true,
  published_at  timestamptz not null default now(),
  created_by    uuid references public.profiles (id) on delete set null,
  created_at    timestamptz not null default now()
);
create index announcements_feed_idx on public.announcements (is_published, published_at desc);

-- ───────── Messaging ─────────
create table public.conversations (
  id               uuid primary key default gen_random_uuid(),
  type             public.conversation_type not null,
  title            text,                          -- community / group chats
  course_id        uuid references public.courses (id) on delete set null,
  direct_key       text unique,                   -- 'uuidA:uuidB' (sorted) for direct chats
  created_by       uuid references public.profiles (id) on delete set null,
  last_message_at  timestamptz,
  created_at       timestamptz not null default now(),
  check ((type = 'direct') = (direct_key is not null))
);
create index conversations_recent_idx on public.conversations (last_message_at desc nulls last);

create table public.conversation_members (
  conversation_id  uuid not null references public.conversations (id) on delete cascade,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  is_moderator     boolean not null default false,
  last_read_at     timestamptz not null default now(),
  muted            boolean not null default false,
  joined_at        timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
create index conversation_members_user_idx on public.conversation_members (user_id);

create table public.messages (
  id               uuid primary key default gen_random_uuid(),
  conversation_id  uuid not null references public.conversations (id) on delete cascade,
  sender_id        uuid not null references public.profiles (id) on delete cascade,
  body             text check (char_length(body) <= 4000),
  image_path       text,                          -- object in message-attachments bucket
  status           public.content_status not null default 'published',
  created_at       timestamptz not null default now(),
  check (coalesce(char_length(body), 0) > 0 or image_path is not null)
);
create index messages_conversation_idx on public.messages (conversation_id, created_at desc);
create index messages_sender_idx on public.messages (sender_id);

create table public.user_blocks (
  blocker_id  uuid not null references public.profiles (id) on delete cascade,
  blocked_id  uuid not null references public.profiles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index user_blocks_blocked_idx on public.user_blocks (blocked_id);

-- ───────── Workshops ─────────
create table public.workshops (
  id                uuid primary key default gen_random_uuid(),
  title             text not null check (char_length(title) between 1 and 200),
  description       text,
  host_name         text,
  cover_url         text,
  starts_at         timestamptz not null,
  ends_at           timestamptz not null,
  access            public.workshop_access not null default 'any_enrolled',
  course_id         uuid references public.courses (id) on delete cascade,
  -- Protected columns: returned only by get_workshop_join() to authorized users.
  meeting_url       text,
  meeting_id        text,
  meeting_passcode  text,
  join_opens_minutes_before integer not null default 15 check (join_opens_minutes_before between 0 and 1440),
  is_published      boolean not null default true,
  reminder_sent_at  timestamptz,
  created_by        uuid references public.profiles (id) on delete set null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  check (ends_at > starts_at),
  check ((access = 'course') = (course_id is not null))
);
create index workshops_schedule_idx on public.workshops (is_published, starts_at);

create table public.workshop_attendance (
  workshop_id  uuid not null references public.workshops (id) on delete cascade,
  user_id      uuid not null references public.profiles (id) on delete cascade,
  joined_at    timestamptz not null default now(),
  join_count   integer not null default 1,
  marked_by    uuid references public.profiles (id) on delete set null,  -- manual admin mark
  primary key (workshop_id, user_id)
);
create index workshop_attendance_user_idx on public.workshop_attendance (user_id);

-- ───────── Notifications ─────────
create table public.notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  type        public.notification_type not null,
  title       text not null,
  body        text,
  data        jsonb not null default '{}',       -- deep-link payload, e.g. {"course_id": "..."}
  read_at     timestamptz,
  pushed_at   timestamptz,                       -- set by send-push Edge Function
  created_at  timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);
create index notifications_unread_idx on public.notifications (user_id) where read_at is null;

-- updated_at triggers
do $$
declare t text;
begin
  foreach t in array array['profiles','courses','modules','topics','lessons','purchase_requests',
                           'enrollments','community_posts','post_comments','workshops']
  loop
    execute format('create trigger %I_updated_at before update on public.%I
                    for each row execute function public.set_updated_at()', t, t);
  end loop;
end $$;

-- ===== migrations/20261208000002_functions.sql =====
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

-- ===== migrations/20261208000003_rls.sql =====
-- BEING BLISSFUL™ — Row Level Security and table privileges.
-- The app is login-only: the anon role gets nothing. Protected columns use column grants.

do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- RPCs: logged-in users only
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
revoke execute on function public.grant_enrollment(uuid, uuid, public.enrollment_source, uuid, uuid, timestamptz) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;

-- ───────── profiles ─────────
-- Other students see only public fields; phone/email via get_my_profile() or admin.
grant select (id, full_name, avatar_url, bio, is_blocked, created_at) on public.profiles to authenticated;
grant update (full_name, email, avatar_url, bio, onboarded) on public.profiles to authenticated;
create policy profiles_select on public.profiles for select to authenticated using (true);
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
create policy profiles_admin_update on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
-- Admins read private columns through the admin_student_directory view / service role on the server.

-- ───────── admin_users ─────────
grant select, insert, update, delete on public.admin_users to authenticated;
create policy admin_users_select on public.admin_users for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy admin_users_write on public.admin_users for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

-- ───────── device_tokens ─────────
grant select, insert, update, delete on public.device_tokens to authenticated;
create policy device_tokens_own on public.device_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ───────── courses / modules / topics ─────────
grant select, insert, update, delete on public.courses, public.modules, public.topics to authenticated;
create policy courses_select on public.courses for select to authenticated
  using (is_published or public.is_admin());
create policy courses_admin on public.courses for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy modules_select on public.modules for select to authenticated
  using (public.is_admin() or (is_published and exists
    (select 1 from public.courses c where c.id = course_id and c.is_published)));
create policy modules_admin on public.modules for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy topics_select on public.topics for select to authenticated
  using (public.is_admin() or (is_published and exists
    (select 1 from public.modules m join public.courses c on c.id = m.course_id
     where m.id = module_id and m.is_published and c.is_published)));
create policy topics_admin on public.topics for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── lessons ─────────
-- Catalogue metadata is visible (so locked courses show their outline);
-- vimeo_video_id / vimeo_hash are NOT granted — use get_lesson_playback().
grant select (id, topic_id, course_id, title, description, duration_seconds, is_preview,
              sort_order, is_published, published_at, created_at, updated_at)
  on public.lessons to authenticated;
grant insert, update, delete on public.lessons to authenticated;
create policy lessons_select on public.lessons for select to authenticated
  using (public.is_admin() or (is_published and exists
    (select 1 from public.courses c where c.id = course_id and c.is_published)));
create policy lessons_admin on public.lessons for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── lesson_resources ─────────
grant select, insert, update, delete on public.lesson_resources to authenticated;
create policy lesson_resources_select on public.lesson_resources for select to authenticated
  using (exists (select 1 from public.lessons l where l.id = lesson_id
                 and (public.has_course_access(l.course_id) or (l.is_preview and l.is_published))));
create policy lesson_resources_admin on public.lesson_resources for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── purchase_requests ─────────
grant select on public.purchase_requests to authenticated;
grant insert (course_id, provider_ref, proof_path, student_note) on public.purchase_requests to authenticated;
grant update (admin_note) on public.purchase_requests to authenticated;   -- admins; status changes via RPC
create policy purchase_select on public.purchase_requests for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy purchase_insert_own on public.purchase_requests for insert to authenticated
  with check (user_id = auth.uid() and provider = 'manual' and public.is_active_user()
              and (proof_path is null or proof_path like auth.uid()::text || '/%'));
create policy purchase_admin_update on public.purchase_requests for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
alter table public.purchase_requests alter column user_id set default auth.uid();

-- ───────── enrollments ─────────  (writes only through RPCs)
grant select on public.enrollments to authenticated;
create policy enrollments_select on public.enrollments for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- ───────── lesson_progress ─────────  (writes through save_lesson_progress)
grant select on public.lesson_progress to authenticated;
create policy lesson_progress_select on public.lesson_progress for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- ───────── community_posts ─────────
grant select on public.community_posts to authenticated;
grant insert (body, image_paths, is_announcement, is_pinned) on public.community_posts to authenticated;
grant update (body, image_paths, status, is_announcement, is_pinned) on public.community_posts to authenticated;
grant delete on public.community_posts to authenticated;
alter table public.community_posts alter column author_id set default auth.uid();
create policy posts_select on public.community_posts for select to authenticated
  using (public.is_admin() or author_id = auth.uid()
         or (status = 'published' and not exists (select 1 from public.user_blocks b
              where b.blocker_id = auth.uid() and b.blocked_id = author_id)));
create policy posts_insert on public.community_posts for insert to authenticated
  with check (author_id = auth.uid() and public.is_active_user()
              and (select bool_and(p like auth.uid()::text || '/%') from unnest(image_paths) p) is not false);
create policy posts_update on public.community_posts for update to authenticated
  using (author_id = auth.uid() or public.is_admin())
  with check (author_id = auth.uid() or public.is_admin());
create policy posts_delete on public.community_posts for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- ───────── post_comments ─────────
grant select, delete on public.post_comments to authenticated;
grant insert (post_id, parent_id, body) on public.post_comments to authenticated;
grant update (body, status) on public.post_comments to authenticated;
alter table public.post_comments alter column author_id set default auth.uid();
create policy comments_select on public.post_comments for select to authenticated
  using (public.is_admin() or author_id = auth.uid()
         or (status = 'published' and not exists (select 1 from public.user_blocks b
              where b.blocker_id = auth.uid() and b.blocked_id = author_id)));
create policy comments_insert on public.post_comments for insert to authenticated
  with check (author_id = auth.uid() and public.is_active_user()
              and exists (select 1 from public.community_posts p where p.id = post_id and p.status = 'published'));
create policy comments_update on public.post_comments for update to authenticated
  using (author_id = auth.uid() or public.is_admin())
  with check ((author_id = auth.uid() and status in ('published', 'removed')) or public.is_admin());
create policy comments_delete on public.post_comments for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- ───────── post_likes ─────────
grant select, insert, delete on public.post_likes to authenticated;
alter table public.post_likes alter column user_id set default auth.uid();
create policy likes_select on public.post_likes for select to authenticated using (true);
create policy likes_insert on public.post_likes for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user());
create policy likes_delete on public.post_likes for delete to authenticated using (user_id = auth.uid());

-- ───────── content_reports ─────────
grant select on public.content_reports to authenticated;
grant insert (target_type, target_id, reason) on public.content_reports to authenticated;
grant update (status) on public.content_reports to authenticated;
alter table public.content_reports alter column reporter_id set default auth.uid();
create policy reports_select on public.content_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_admin());
create policy reports_insert on public.content_reports for insert to authenticated
  with check (reporter_id = auth.uid());
create policy reports_admin_update on public.content_reports for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── announcements ─────────
grant select, insert, update, delete on public.announcements to authenticated;
create policy announcements_select on public.announcements for select to authenticated
  using ((is_published and published_at <= now()) or public.is_admin());
create policy announcements_admin on public.announcements for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── conversations / members / messages ─────────
grant select on public.conversations to authenticated;
grant insert (type, title, course_id), update (title), delete on public.conversations to authenticated;
create policy conversations_select on public.conversations for select to authenticated
  using (public.is_conversation_member(id) or public.is_admin());
create policy conversations_admin on public.conversations for all to authenticated
  using (public.is_admin()) with check (public.is_admin() and type <> 'direct');

grant select, delete on public.conversation_members to authenticated;
grant insert (conversation_id, user_id, is_moderator) on public.conversation_members to authenticated;
grant update (muted) on public.conversation_members to authenticated;
create policy members_select on public.conversation_members for select to authenticated
  using (public.is_conversation_member(conversation_id) or public.is_admin());
create policy members_update_own on public.conversation_members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy members_leave on public.conversation_members for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy members_admin_insert on public.conversation_members for insert to authenticated
  with check (public.is_admin());

grant select on public.messages to authenticated;
grant insert (conversation_id, body, image_path) on public.messages to authenticated;
grant update (status) on public.messages to authenticated;
alter table public.messages alter column sender_id set default auth.uid();
create policy messages_select on public.messages for select to authenticated
  using (public.is_admin()
         or (public.is_conversation_member(conversation_id)
             and (status = 'published' or sender_id = auth.uid())));
create policy messages_insert on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.is_active_user()
              and public.is_conversation_member(conversation_id)
              and (image_path is null or image_path like conversation_id::text || '/%'));
create policy messages_admin_update on public.messages for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── user_blocks ─────────
grant select, insert, delete on public.user_blocks to authenticated;
alter table public.user_blocks alter column blocker_id set default auth.uid();
create policy blocks_own on public.user_blocks for all to authenticated
  using (blocker_id = auth.uid() or public.is_admin()) with check (blocker_id = auth.uid());

-- ───────── workshops ─────────
-- meeting_url / meeting_id / meeting_passcode are NOT granted — use get_workshop_join().
grant select (id, title, description, host_name, cover_url, starts_at, ends_at, access, course_id,
              join_opens_minutes_before, is_published, created_at, updated_at)
  on public.workshops to authenticated;
grant insert, update, delete on public.workshops to authenticated;
create policy workshops_select on public.workshops for select to authenticated
  using (is_published or public.is_admin());
create policy workshops_admin on public.workshops for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

grant select, insert, update, delete on public.workshop_attendance to authenticated;
create policy attendance_select on public.workshop_attendance for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy attendance_admin on public.workshop_attendance for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ───────── notifications ─────────
grant select, delete on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant insert (user_id, type, title, body, data) on public.notifications to authenticated;
create policy notifications_own on public.notifications for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy notifications_read on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notifications_delete on public.notifications for delete to authenticated
  using (user_id = auth.uid());
create policy notifications_admin_insert on public.notifications for insert to authenticated
  with check (public.is_admin());

-- ───────── Admin student directory (includes private contact fields) ─────────
create or replace function public.admin_list_students(
  p_search text default null, p_limit integer default 50, p_offset integer default 0)
returns table (id uuid, full_name text, phone text, email text, avatar_url text, is_blocked boolean,
               created_at timestamptz, active_enrollments bigint, total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query
    select p.id, p.full_name, p.phone, p.email, p.avatar_url, p.is_blocked, p.created_at,
           (select count(*) from public.enrollments e where e.user_id = p.id and e.status = 'active'),
           count(*) over ()
    from public.profiles p
    where p_search is null or p.full_name ilike '%' || p_search || '%'
       or p.phone like '%' || p_search || '%' or p.email ilike '%' || p_search || '%'
    order by p.created_at desc
    limit least(greatest(p_limit, 1), 500) offset greatest(p_offset, 0);
end $$;
revoke execute on function public.admin_list_students(text, integer, integer) from public, anon;
grant execute on function public.admin_list_students(text, integer, integer) to authenticated;

-- ===== migrations/20261208000004_storage.sql =====
-- BEING BLISSFUL™ — Storage buckets and policies.
-- Path conventions (first folder decides ownership):
--   avatars/{user_id}/...               public read, owner write
--   community-images/{user_id}/...      signed-in read, owner write
--   payment-proofs/{user_id}/...        owner + admin read, owner write (no overwrite)
--   message-attachments/{conversation_id}/...  conversation members only
--   course-resources/{course_id}/...    enrolled students read, admin write

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatars',             'avatars',             true,  2097152,  array['image/jpeg','image/png','image/webp']),
  ('community-images',    'community-images',    false, 5242880,  array['image/jpeg','image/png','image/webp']),
  ('payment-proofs',      'payment-proofs',      false, 5242880,  array['image/jpeg','image/png','image/webp','application/pdf']),
  ('message-attachments', 'message-attachments', false, 5242880,  array['image/jpeg','image/png','image/webp']),
  ('course-resources',    'course-resources',    false, 52428800, array['application/pdf'])
on conflict (id) do nothing;

create or replace function public.storage_first_folder(p_name text) returns text
language sql immutable set search_path = '' as $$ select split_part(p_name, '/', 1) $$;

create or replace function public.can_read_course_resource(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (
    select 1 from public.lesson_resources r join public.lessons l on l.id = r.lesson_id
    where r.storage_path = p_name and l.is_published
      and (public.has_course_access(l.course_id) or l.is_preview));
$$;
create or replace function public.can_access_attachment(p_name text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v uuid;
begin
  begin v := split_part(p_name, '/', 1)::uuid; exception when others then return false; end;
  return public.is_admin() or public.is_conversation_member(v);
end $$;
grant execute on function public.storage_first_folder(text), public.can_read_course_resource(text),
  public.can_access_attachment(text) to authenticated;

-- avatars
create policy avatars_read on storage.objects for select using (bucket_id = 'avatars');
create policy avatars_write on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and public.storage_first_folder(name) = auth.uid()::text);
create policy avatars_update on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and public.storage_first_folder(name) = auth.uid()::text);
create policy avatars_delete on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and public.storage_first_folder(name) = auth.uid()::text);

-- community images
create policy community_read on storage.objects for select to authenticated
  using (bucket_id = 'community-images');
create policy community_write on storage.objects for insert to authenticated
  with check (bucket_id = 'community-images' and public.storage_first_folder(name) = auth.uid()::text
              and public.is_active_user());
create policy community_delete on storage.objects for delete to authenticated
  using (bucket_id = 'community-images'
         and (public.storage_first_folder(name) = auth.uid()::text or public.is_admin()));

-- payment proofs (insert only — no overwrite of submitted evidence)
create policy proofs_read on storage.objects for select to authenticated
  using (bucket_id = 'payment-proofs'
         and (public.storage_first_folder(name) = auth.uid()::text or public.is_admin()));
create policy proofs_write on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-proofs' and public.storage_first_folder(name) = auth.uid()::text);

-- message attachments
create policy attachments_read on storage.objects for select to authenticated
  using (bucket_id = 'message-attachments' and public.can_access_attachment(name));
create policy attachments_write on storage.objects for insert to authenticated
  with check (bucket_id = 'message-attachments' and public.is_active_user()
              and public.can_access_attachment(name));

-- course resources (PDFs)
create policy resources_read on storage.objects for select to authenticated
  using (bucket_id = 'course-resources' and public.can_read_course_resource(name));
create policy resources_admin on storage.objects for all to authenticated
  using (bucket_id = 'course-resources' and public.is_admin())
  with check (bucket_id = 'course-resources' and public.is_admin());

-- ===== migrations/20261208000005_realtime.sql =====
-- BEING BLISSFUL™ — Realtime. RLS still applies to every change event.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table
      public.messages, public.conversation_members, public.notifications, public.community_posts;
  end if;
end $$;

-- ===== migrations/20261208000006_saved_courses.sql =====
-- Courses a student bookmarked ("Saved" tab).
create table public.saved_courses (
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  course_id   uuid not null references public.courses (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, course_id)
);
alter table public.saved_courses enable row level security;
revoke all on public.saved_courses from anon, authenticated;
grant select, delete on public.saved_courses to authenticated;
grant insert (course_id) on public.saved_courses to authenticated;
create policy saved_courses_own on public.saved_courses for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ===== migrations/20261208000007_admin_purchase_queue.sql =====
-- Admin payment verification queue: request + student contact + course, in one call.
create or replace function public.admin_purchase_requests(
  p_status public.purchase_status default 'pending', p_limit integer default 100, p_offset integer default 0)
returns table (
  id uuid, created_at timestamptz, status public.purchase_status, amount_inr numeric, provider public.payment_provider,
  provider_ref text, proof_path text, student_note text, admin_note text, reviewed_at timestamptz,
  user_id uuid, student_name text, student_phone text, student_email text,
  course_id uuid, course_title text, course_price numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return query
    select r.id, r.created_at, r.status, r.amount_inr, r.provider, r.provider_ref, r.proof_path, r.student_note,
           r.admin_note, r.reviewed_at, p.id, p.full_name, p.phone, p.email, c.id, c.title, c.price_inr
    from public.purchase_requests r
    join public.profiles p on p.id = r.user_id
    join public.courses c on c.id = r.course_id
    where r.status = p_status
    order by case when p_status = 'pending' then r.created_at end asc,
             r.created_at desc
    limit least(greatest(p_limit, 1), 500) offset greatest(p_offset, 0);
end $$;
revoke execute on function public.admin_purchase_requests(public.purchase_status, integer, integer) from public, anon;
grant execute on function public.admin_purchase_requests(public.purchase_status, integer, integer) to authenticated;

-- ===== migrations/20261208000008_admin_tools.sql =====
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

-- ===== migrations/20261209000009_email_cart_razorpay_activity.sql =====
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

-- ===== migrations/20261214000010_guest_catalogue.sql =====
-- Guest browsing: signed-out visitors (after "Skip" on the sign-in screen) may read the
-- PUBLISHED course catalogue and curriculum outline. Nothing else is opened to anon:
-- no videos (vimeo ids stay ungranted), no resources, no enrollments, prices only.
-- Idempotent: safe to run more than once.

grant select (id, slug, title, subtitle, description, thumbnail_url, price_inr, is_free,
              payment_instructions, access_days, is_published, sort_order)
  on public.courses to anon;
grant select (id, course_id, title, description, sort_order, is_published) on public.modules to anon;
grant select (id, module_id, title, sort_order, is_published) on public.topics to anon;
grant select (id, topic_id, course_id, title, description, duration_seconds, is_preview,
              sort_order, is_published)
  on public.lessons to anon;

drop policy if exists courses_guest_select on public.courses;
create policy courses_guest_select on public.courses for select to anon
  using (is_published);

drop policy if exists modules_guest_select on public.modules;
create policy modules_guest_select on public.modules for select to anon
  using (is_published and exists
    (select 1 from public.courses c where c.id = course_id and c.is_published));

drop policy if exists topics_guest_select on public.topics;
create policy topics_guest_select on public.topics for select to anon
  using (is_published and exists
    (select 1 from public.modules m join public.courses c on c.id = m.course_id
     where m.id = module_id and m.is_published and c.is_published));

drop policy if exists lessons_guest_select on public.lessons;
create policy lessons_guest_select on public.lessons for select to anon
  using (is_published and exists
    (select 1 from public.courses c where c.id = course_id and c.is_published));

-- ===== migrations/20261229000011_vision_boards.sql =====
-- Vision Board Maker: boards, private photos, activity tracking and the optional paid version.
-- Boards are personal: only their owner can read them. Admins see activity and totals, never the contents.
-- Idempotent: safe to run more than once.

-- ───────── Settings (one row) ─────────
create table if not exists public.vision_board_settings (
  id                boolean primary key default true check (id),
  paid_mode         boolean not null default false,
  -- Students who own this course have the full version, so the existing cart, Razorpay,
  -- bank-transfer and enrollment tools sell and manage it.
  unlock_course_id  uuid references public.courses (id) on delete set null,
  free_boards       integer not null default 1 check (free_boards between 0 and 20),
  updated_at        timestamptz not null default now()
);
insert into public.vision_board_settings (id) values (true) on conflict do nothing;
alter table public.vision_board_settings enable row level security;
revoke all on public.vision_board_settings from anon, authenticated;

-- ───────── Boards ─────────
create table if not exists public.vision_boards (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  client_name  text not null default '' check (char_length(client_name) <= 80),
  theme_name   text not null check (char_length(btrim(theme_name)) between 1 and 80),
  start_date   date not null,
  deadline     date not null,
  is_complete  boolean not null default false,
  content      jsonb not null default '{}'::jsonb
               check (jsonb_typeof(content) = 'object' and octet_length(content::text) < 200000),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  check (deadline >= start_date)
);
create index if not exists vision_boards_user_idx on public.vision_boards (user_id, updated_at desc);

create or replace function public.touch_vision_board() returns trigger
language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists vision_boards_touch on public.vision_boards;
create trigger vision_boards_touch before update on public.vision_boards
  for each row execute function public.touch_vision_board();

-- The paid version applies only while its course can actually be bought.
create or replace function public.vision_board_paid_course() returns uuid
language sql stable security definer set search_path = '' as $$
  select c.id from public.vision_board_settings s join public.courses c on c.id = s.unlock_course_id
   where s.paid_mode and c.is_published and not c.is_free and c.price_inr > 0;
$$;
create or replace function public.has_full_vision_board() returns boolean
language sql stable security definer set search_path = '' as $$
  select public.vision_board_paid_course() is null
      or public.has_course_access(public.vision_board_paid_course());
$$;
create or replace function public.can_create_vision_board() returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_active_user()
     and (select count(*) from public.vision_boards where user_id = auth.uid())
         < case when public.has_full_vision_board() then 50
                else (select free_boards from public.vision_board_settings) end;
$$;
create or replace function public.get_vision_board_access() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'paid_mode',   c.id is not null,
    'unlocked',    public.has_full_vision_board(),
    'course_id',   c.id,
    'price_inr',   c.price_inr,
    'free_boards', s.free_boards)
  from public.vision_board_settings s left join public.courses c on c.id = public.vision_board_paid_course();
$$;
revoke execute on function public.vision_board_paid_course(), public.has_full_vision_board(),
  public.can_create_vision_board(), public.get_vision_board_access() from public, anon;
revoke execute on function public.vision_board_paid_course(), public.has_full_vision_board() from authenticated;
grant execute on function public.can_create_vision_board(), public.get_vision_board_access() to authenticated;

alter table public.vision_boards enable row level security;
revoke all on public.vision_boards from anon, authenticated;
grant select, delete on public.vision_boards to authenticated;
grant insert (client_name, theme_name, start_date, deadline, is_complete, content),
      update (client_name, theme_name, start_date, deadline, is_complete, content)
  on public.vision_boards to authenticated;
drop policy if exists vision_boards_select on public.vision_boards;
drop policy if exists vision_boards_insert on public.vision_boards;
drop policy if exists vision_boards_update on public.vision_boards;
drop policy if exists vision_boards_delete on public.vision_boards;
create policy vision_boards_select on public.vision_boards for select to authenticated using (user_id = auth.uid());
create policy vision_boards_insert on public.vision_boards for insert to authenticated
  with check (user_id = auth.uid() and public.can_create_vision_board());
create policy vision_boards_update on public.vision_boards for update to authenticated
  using (user_id = auth.uid() and public.is_active_user()) with check (user_id = auth.uid());
create policy vision_boards_delete on public.vision_boards for delete to authenticated using (user_id = auth.uid());

-- ───────── Photos: vision-board-photos/{user_id}/... (owner only) ─────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('vision-board-photos', 'vision-board-photos', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
drop policy if exists vision_photos_read on storage.objects;
drop policy if exists vision_photos_write on storage.objects;
drop policy if exists vision_photos_delete on storage.objects;
create policy vision_photos_read on storage.objects for select to authenticated
  using (bucket_id = 'vision-board-photos' and public.storage_first_folder(name) = auth.uid()::text);
create policy vision_photos_write on storage.objects for insert to authenticated
  with check (bucket_id = 'vision-board-photos' and public.storage_first_folder(name) = auth.uid()::text
              and public.is_active_user());
create policy vision_photos_delete on storage.objects for delete to authenticated
  using (bucket_id = 'vision-board-photos' and public.storage_first_folder(name) = auth.uid()::text);

-- ───────── Activity ─────────
create or replace function public.track_vision_board() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    perform public.write_activity(old.user_id, 'vision_board_deleted', 'vision_board', old.id);
  elsif new.is_complete and (tg_op = 'INSERT' or not old.is_complete) then
    perform public.write_activity(new.user_id, 'vision_board_created', 'vision_board', new.id);
  end if;
  return coalesce(new, old);
end $$;
revoke execute on function public.track_vision_board() from public, anon, authenticated;
drop trigger if exists vision_boards_activity on public.vision_boards;
create trigger vision_boards_activity after insert or update of is_complete or delete on public.vision_boards
  for each row execute function public.track_vision_board();

-- Same as before, plus the download event the app reports.
create or replace function public.log_activity(p_event text, p_entity_type text default null,
  p_entity_id uuid default null, p_meta jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Not authorized' using errcode = '42501'; end if;
  if p_event not in ('login', 'app_open', 'view_course', 'view_lesson', 'open_resource', 'checkout_started',
                     'checkout_failed', 'checkout_cancelled', 'search', 'settings_changed', 'logout',
                     'vision_board_downloaded') then
    raise exception 'Unknown event';
  end if;
  -- simple flood guard: at most 300 client events per user per hour
  if (select count(*) from public.activity_log where user_id = auth.uid()
        and created_at > now() - interval '1 hour') >= 300 then return; end if;
  perform public.write_activity(auth.uid(), p_event, p_entity_type, p_entity_id, coalesce(p_meta, '{}'::jsonb));
end $$;
grant execute on function public.log_activity(text, text, uuid, jsonb) to authenticated;

-- ───────── Admin ─────────
create or replace function public.admin_vision_board_overview() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return (select jsonb_build_object(
    'paid_mode', s.paid_mode, 'course_id', s.unlock_course_id, 'free_boards', s.free_boards,
    'charging', public.vision_board_paid_course() is not null,
    'boards', (select count(*) from public.vision_boards where is_complete),
    'students', (select count(distinct user_id) from public.vision_boards where is_complete),
    'boards_7d', (select count(*) from public.vision_boards where is_complete and created_at > now() - interval '7 days'),
    'downloads', (select count(*) from public.activity_log where event = 'vision_board_downloaded'))
    from public.vision_board_settings s);
end $$;

create or replace function public.admin_set_vision_board_access(p_paid boolean, p_course_id uuid, p_free_boards integer default 1)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  if p_paid and not exists (select 1 from public.courses c where c.id = p_course_id and c.is_published
                            and not c.is_free and c.price_inr > 0) then
    raise exception 'Choose a published course with a price to sell the Vision Board Maker';
  end if;
  update public.vision_board_settings
     set paid_mode = p_paid, unlock_course_id = p_course_id, free_boards = p_free_boards, updated_at = now();
end $$;
revoke execute on function public.admin_vision_board_overview(),
  public.admin_set_vision_board_access(boolean, uuid, integer) from public, anon;
grant execute on function public.admin_vision_board_overview(),
  public.admin_set_vision_board_access(boolean, uuid, integer) to authenticated;
