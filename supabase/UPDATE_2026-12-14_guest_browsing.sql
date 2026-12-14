-- BEING BLISSFUL™ update (2026-12-14): guest course browsing for the sign-in screen's Skip button.
-- Paste into Supabase → SQL Editor → Run. Safe to run twice.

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
