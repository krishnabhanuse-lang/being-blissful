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
