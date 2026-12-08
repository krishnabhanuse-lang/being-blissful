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
