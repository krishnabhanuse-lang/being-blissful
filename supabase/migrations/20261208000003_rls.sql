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
