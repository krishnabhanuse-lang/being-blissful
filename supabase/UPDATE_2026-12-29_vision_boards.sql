-- BEING BLISSFUL™ update (2026-12-29): Vision Board Maker.
-- Run after UPDATE_2026-12-09 and UPDATE_2026-12-14. Paste into Supabase → SQL Editor → Run. Safe to run twice.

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
