-- TEST ONLY: security behaviour checks. Run after 00_supabase_shim.sql and all migrations.
\set ON_ERROR_STOP 1
\set QUIET 1
create schema test;
grant usage on schema test to authenticated, anon, service_role;
create table test.results (n serial, label text, passed boolean, detail text);
grant all on test.results to authenticated, anon, service_role; grant usage on sequence test.results_n_seq to authenticated, anon, service_role;
create function test.ok(cond boolean, label text) returns void language plpgsql as $$
begin insert into test.results (label, passed) values (label, coalesce(cond, false)); end $$;
create function test.throws(stmt text, pattern text, label text) returns void language plpgsql as $$
begin
  execute stmt;
  insert into test.results (label, passed, detail) values (label, false, 'no error');
exception when others then
  insert into test.results (label, passed, detail) values (label, sqlerrm ilike '%' || pattern || '%', sqlerrm);
end $$;
create function test.as_user(u uuid) returns void language sql as
  $$ select set_config('request.jwt.claim.sub', coalesce(u::text, ''), false) $$;
grant execute on all functions in schema test to authenticated, anon, service_role;

-- ── Fixtures (as postgres) ──
insert into auth.users (id, phone, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '919876500001', '{"full_name":"Asha"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', '919876500002', '{"full_name":"Bala"}'),
  ('cccccccc-0000-0000-0000-000000000003', '919876500003', '{"full_name":"Coach"}');
\set A '''aaaaaaaa-0000-0000-0000-000000000001'''
\set B '''bbbbbbbb-0000-0000-0000-000000000002'''
\set ADM '''cccccccc-0000-0000-0000-000000000003'''
insert into public.admin_users (user_id, role) values (:ADM, 'super_admin');
insert into public.courses (id, slug, title, price_inr, is_published, payment_instructions, access_days)
  values ('c0000000-0000-0000-0000-000000000001', 'law-of-attraction', 'Law of Attraction', 4999, true, 'UPI: example@upi', 365);
insert into public.modules (id, course_id, title) values ('d0000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'Module 1');
insert into public.topics (id, module_id, title) values ('e0000000-0000-0000-0000-000000000001', 'd0000000-0000-0000-0000-000000000001', 'Topic 1');
insert into public.lessons (id, topic_id, title, vimeo_video_id, vimeo_hash, is_preview) values
  ('f0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001', 'Paid lesson', '111111', 'abc', false),
  ('f0000000-0000-0000-0000-000000000002', 'e0000000-0000-0000-0000-000000000001', 'Preview lesson', '222222', null, true);
insert into public.lesson_resources (lesson_id, title, storage_path) values
  ('f0000000-0000-0000-0000-000000000001', 'Workbook', 'c0000000-0000-0000-0000-000000000001/workbook.pdf');
insert into storage.objects (bucket_id, name) values ('course-resources', 'c0000000-0000-0000-0000-000000000001/workbook.pdf');
insert into public.workshops (id, title, starts_at, ends_at, access, course_id, meeting_url, meeting_id, meeting_passcode)
  values ('90000000-0000-0000-0000-000000000001', 'Live Q&A', now() + interval '2 days', now() + interval '2 days 1 hour',
          'course', 'c0000000-0000-0000-0000-000000000001', 'https://zoom.us/j/123', '123', 'pass');

select test.ok((select phone from public.profiles where id = :A) = '+919876500001', 'profile auto-created with +91 phone');
select test.ok((select course_id from public.lessons where id = 'f0000000-0000-0000-0000-000000000001') = 'c0000000-0000-0000-0000-000000000001', 'lesson.course_id derived from topic');

-- ── anon (guest after "Skip"): published catalogue outline only ──
set role anon; select test.as_user(null);
select test.ok((select count(*) from public.courses) = (select count(*) from public.courses where is_published), 'guest sees only published courses');
select test.ok((select count(*) from public.lessons) = 2, 'guest sees the published course outline');
select test.throws('select created_at from public.courses', 'permission denied', 'guest reads only catalogue columns');
select test.throws('select vimeo_video_id from public.lessons', 'permission denied', 'guest cannot read vimeo ids');
select test.throws('select * from public.lesson_resources', 'permission denied', 'guest cannot read lesson resources');
select test.throws('select * from public.enrollments', 'permission denied', 'guest cannot read enrollments');
select test.throws('select * from public.profiles', 'permission denied', 'guest cannot read profiles');
select test.throws($$select * from public.get_lesson_playback('f0000000-0000-0000-0000-000000000001')$$, 'permission denied', 'guest cannot get playback');
reset role;

-- ── Student A, not enrolled ──
set role authenticated; select test.as_user(:A);
select test.ok((select count(*) from public.lessons) = 2, 'student sees course outline (lesson titles)');
select test.throws('select vimeo_video_id from public.lessons', 'permission denied', 'student cannot read vimeo ids directly');
select test.throws('select phone from public.profiles', 'permission denied', 'student cannot read phone numbers');
select test.ok((select phone from public.get_my_profile()) = '+919876500001', 'get_my_profile returns own phone');
select test.throws($$select * from public.get_lesson_playback('f0000000-0000-0000-0000-000000000001')$$, 'locked', 'locked lesson playback refused');
select test.ok((select vimeo_video_id from public.get_lesson_playback('f0000000-0000-0000-0000-000000000002')) = '222222', 'preview lesson plays without enrollment');
select test.ok((select count(*) from public.lesson_resources) = 0, 'locked course PDFs hidden');
select test.ok((select count(*) from storage.objects where bucket_id = 'course-resources') = 0, 'locked course PDF file unreadable');
select test.throws($$select * from public.get_workshop_join('90000000-0000-0000-0000-000000000001')$$, 'not authorized', 'non-enrolled cannot get workshop link');
select test.throws('select meeting_url from public.workshops', 'permission denied', 'meeting url column hidden');
select test.throws($$insert into public.enrollments (user_id, course_id, source) values (auth.uid(), 'c0000000-0000-0000-0000-000000000001', 'purchase')$$, 'permission denied', 'student cannot self-enroll');
select test.throws($$select public.grant_enrollment(auth.uid(), 'c0000000-0000-0000-0000-000000000001', 'purchase')$$, 'permission denied', 'grant_enrollment not callable by students');
select test.throws($$insert into public.purchase_requests (course_id, provider_ref, amount_inr) values ('c0000000-0000-0000-0000-000000000001', 'UTR1', 1)$$, 'permission denied', 'student cannot set purchase amount');
insert into public.purchase_requests (course_id, provider_ref, proof_path) values ('c0000000-0000-0000-0000-000000000001', 'UTR123456', :A || '/proof.jpg');
select test.ok((select amount_inr from public.purchase_requests) = 4999, 'purchase amount taken from course price');
select test.throws($$insert into public.purchase_requests (course_id, provider_ref) values ('c0000000-0000-0000-0000-000000000001', 'UTR999')$$, 'duplicate', 'only one pending request per course');
select test.throws($$select public.approve_purchase_request((select id from public.purchase_requests limit 1))$$, 'not authorized', 'student cannot approve own payment');
insert into storage.objects (bucket_id, name) values ('payment-proofs', :A || '/proof.jpg');
select test.throws($$insert into storage.objects (bucket_id, name) values ('payment-proofs', 'bbbbbbbb-0000-0000-0000-000000000002/x.jpg')$$, 'row-level security', 'cannot upload proof into another user folder');
reset role;

-- ── Student B cannot see A's purchase or proof ──
set role authenticated; select test.as_user(:B);
select test.ok((select count(*) from public.purchase_requests) = 0, 'other students cannot see purchase requests');
select test.ok((select count(*) from storage.objects where bucket_id = 'payment-proofs') = 0, 'other students cannot see payment proofs');
reset role;

-- ── Admin approves ──
set role authenticated; select test.as_user(:ADM);
select test.ok((select count(*) from storage.objects where bucket_id = 'payment-proofs') = 1, 'admin can see payment proofs');
select test.ok((select count(*) from public.admin_list_students()) = 3, 'admin can list students with contact details');
select test.ok((select student_phone = '+919876500001' and course_title = 'Law of Attraction'
                from public.admin_purchase_requests('pending')), 'admin payment queue shows student and course');
select public.approve_purchase_request((select id from public.purchase_requests limit 1), 'Verified UTR');
reset role;
set role authenticated; select test.as_user(:B);
select test.throws('select * from public.admin_list_students()', 'not authorized', 'student cannot list student contacts');
select test.throws('select * from public.admin_purchase_requests()', 'not authorized', 'student cannot read payment queue');
reset role;

-- ── A now enrolled ──
set role authenticated; select test.as_user(:A);
select test.ok((select status from public.enrollments) = 'active', 'enrollment active after approval');
select test.ok((select expires_at::date from public.enrollments) = (now() + interval '365 days')::date, 'access_days applied');
select test.ok(exists (select 1 from public.notifications where type = 'enrollment'), 'student notified of enrollment');
select test.ok((select vimeo_video_id from public.get_lesson_playback('f0000000-0000-0000-0000-000000000001')) = '111111', 'enrolled student can play lesson');
select test.ok((select count(*) from public.lesson_resources) = 1, 'enrolled student sees PDFs');
select test.ok((select count(*) from storage.objects where bucket_id = 'course-resources') = 1, 'enrolled student can download PDF');
select public.save_lesson_progress('f0000000-0000-0000-0000-000000000001', 120);
select public.save_lesson_progress('f0000000-0000-0000-0000-000000000002', 30, true);
select test.ok((select position_seconds from public.get_lesson_playback('f0000000-0000-0000-0000-000000000001')) = 120, 'resume position saved');
select test.ok((select completed_lessons = 1 and total_lessons = 2 and last_lesson_id = 'f0000000-0000-0000-0000-000000000002'
                from public.get_my_course_progress()), 'course progress and last lesson');
select test.throws($$select * from public.get_workshop_join('90000000-0000-0000-0000-000000000001')$$, 'not opened', 'workshop link not given before join window');
reset role;
update public.workshops set starts_at = now() - interval '5 minutes', ends_at = now() + interval '1 hour';
set role authenticated; select test.as_user(:A);
select test.ok((select meeting_url from public.get_workshop_join('90000000-0000-0000-0000-000000000001')) = 'https://zoom.us/j/123', 'enrolled student gets workshop link in window');
select test.ok((select count(*) from public.workshop_attendance) = 1, 'attendance recorded on join');
reset role;

-- ── Community ──
set role authenticated; select test.as_user(:A);
insert into public.community_posts (body, is_announcement) values ('Grateful today!', true);
select test.ok((select not is_announcement from public.community_posts limit 1), 'students cannot post announcements');
select test.throws($$insert into public.community_posts (body, image_paths) values ('x', array['bbbbbbbb-0000-0000-0000-000000000002/a.jpg'])$$, 'row-level security', 'cannot attach another user''s image');
reset role;
set role authenticated; select test.as_user(:B);
insert into public.post_likes (post_id) select id from public.community_posts;
insert into public.post_comments (post_id, body) select id, 'Lovely' from public.community_posts;
select test.ok((select like_count = 1 and comment_count = 1 from public.community_posts), 'like and comment counters update');
select test.throws('update public.community_posts set like_count = 999', 'permission denied', 'counters cannot be edited');
update public.community_posts set body = 'hacked';
select test.ok((select body from public.community_posts) = 'Grateful today!', 'cannot edit another student''s post');
reset role;
set role authenticated; select test.as_user(:A);
insert into public.post_comments (post_id, parent_id, body) select post_id, id, 'Thanks!' from public.post_comments;
insert into public.post_comments (post_id, parent_id, body)
  select post_id, id, 'Nested' from public.post_comments where parent_id is not null;
select test.ok((select count(*) from public.post_comments where parent_id is not null
                and parent_id in (select id from public.post_comments where parent_id is null)) = 2, 'replies kept one level deep');
insert into public.content_reports (target_type, target_id, reason) select 'comment', id, 'spam' from public.post_comments where body = 'Lovely';
reset role;
set role authenticated; select test.as_user(:ADM);
select public.admin_moderate('comment', (select id from public.post_comments where body = 'Lovely'), 'removed');
reset role;
set role authenticated; select test.as_user(:A);
select test.ok(not exists (select 1 from public.post_comments where body = 'Lovely'), 'moderated comment hidden');
select test.ok((select comment_count from public.community_posts) = 2, 'comment count excludes removed');
reset role;

-- ── Messaging ──
set role authenticated; select test.as_user(:A);
select public.start_direct_conversation(:B) as conv \gset
select test.ok(public.start_direct_conversation(:B) = :'conv', 'direct conversation reused');
insert into public.messages (conversation_id, body) values (:'conv', 'Hi Bala');
reset role;
set role authenticated; select test.as_user(:B);
select test.ok((select unread from public.get_my_unread_counts()) = 1, 'unread count');
select public.mark_conversation_read(:'conv');
select test.ok(not exists (select 1 from public.get_my_unread_counts()), 'mark read clears unread');
insert into public.user_blocks (blocked_id) values (:A);
reset role;
set role authenticated; select test.as_user(:A);
select test.throws(format('insert into public.messages (conversation_id, body) values (%L, %L)', :'conv', 'Hello?'), 'unavailable', 'blocked user cannot message');
reset role;
set role authenticated; select test.as_user(:ADM);
select test.ok((select count(*) from public.messages) = 1, 'admin can moderate messages');
select public.admin_revoke_course_access(:A, 'c0000000-0000-0000-0000-000000000001');
reset role;
set role authenticated; select test.as_user(:A);
select test.throws($$select * from public.get_lesson_playback('f0000000-0000-0000-0000-000000000001')$$, 'locked', 'revoked access locks lessons again');
select test.throws($$select public.save_lesson_progress('f0000000-0000-0000-0000-000000000001', 5)$$, 'not authorized', 'revoked student cannot save progress');
reset role;

-- ── Saved courses ──
set role authenticated; select test.as_user(:A);
insert into public.saved_courses (course_id) values ('c0000000-0000-0000-0000-000000000001');
reset role;
set role authenticated; select test.as_user(:B);
select test.ok((select count(*) from public.saved_courses) = 0, 'saved courses are private');
select test.throws($$insert into public.saved_courses (user_id, course_id) values ('aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001')$$, 'permission denied', 'cannot save courses for someone else');
reset role;

-- ── Admin tools (migration 8) ──
set role authenticated; select test.as_user(:A);
select test.throws('select public.admin_dashboard_stats()', 'not authorized', 'student cannot read dashboard stats');
select test.throws($$select * from public.admin_course_lessons('c0000000-0000-0000-0000-000000000001')$$, 'not authorized', 'student cannot read lesson vimeo ids via admin RPC');
select test.throws('select * from public.admin_list_workshops()', 'not authorized', 'student cannot read meeting links via admin RPC');
select test.throws($$select * from public.admin_import_students('[]')$$, 'not authorized', 'student cannot import students');
select test.throws($$select public.admin_send_notification('all', 'Hi')$$, 'not authorized', 'student cannot broadcast notifications');
select test.ok((select count(*) from public.student_invites) = 0, 'student cannot see invites');
reset role;
set role authenticated; select test.as_user(:ADM);
select test.ok((public.admin_dashboard_stats() ->> 'students')::int = 2, 'dashboard counts students (excludes admins)');
select test.ok((select vimeo_video_id from public.admin_course_lessons('c0000000-0000-0000-0000-000000000001') where id = 'f0000000-0000-0000-0000-000000000001') = '111111', 'admin reads vimeo id');
select test.ok((select meeting_passcode from public.admin_list_workshops() limit 1) = 'pass', 'admin reads meeting passcode');
select test.ok((select count(*) from public.admin_import_students('[
  {"phone":"98765 00002","courses":["law-of-attraction"]},
  {"phone":"+91 98765 00099","full_name":"New Student","email":"new@example.com","courses":["law-of-attraction","nope"]},
  {"phone":"12345"}]') where outcome in ('enrolled_existing','invited')) = 2, 'CSV import: existing enrolled, new invited');
select test.ok((select outcome from public.admin_import_students('[{"phone":"12345"}]')) = 'error', 'CSV import rejects bad phone');
select test.ok(exists (select 1 from public.enrollments where user_id = :B and status = 'active' and source = 'csv_import'), 'CSV import enrolls existing student');
select test.ok(public.admin_send_notification('course', 'Live today', 'See you', 'c0000000-0000-0000-0000-000000000001') = 1, 'broadcast to course enrollees');
select test.ok((public.admin_get_student(:B) -> 'enrollments' -> 0 ->> 'total')::int = 2, 'student detail includes progress totals');
select test.ok((select count(*) from public.admin_progress_report('c0000000-0000-0000-0000-000000000001')) = 2, 'progress report lists enrolled students');
select test.ok((select count(*) from public.admin_list_reports('actioned')) >= 1, 'admin lists actioned reports');
reset role;
-- invite is claimed when that phone signs up
insert into auth.users (id, phone) values ('dddddddd-0000-0000-0000-000000000004', '919876500099');
select test.ok((select full_name from public.profiles where id = 'dddddddd-0000-0000-0000-000000000004') = 'New Student', 'invite fills profile on sign-up');
select test.ok(exists (select 1 from public.enrollments where user_id = 'dddddddd-0000-0000-0000-000000000004' and source = 'csv_import'), 'invite grants courses on sign-up');
select test.ok((select claimed_by from public.student_invites where phone = '+919876500099') = 'dddddddd-0000-0000-0000-000000000004', 'invite marked claimed');

-- ── Email sign-up, settings, cart, Razorpay, activity (migration 9) ──
insert into public.courses (id, slug, title, price_inr, is_published)
  values ('c0000000-0000-0000-0000-000000000002', 'money-mindset', 'Money Mindset', 1999, true),
         ('c0000000-0000-0000-0000-000000000003', 'free-intro', 'Free Intro', 0, true);
update public.courses set is_free = true where id = 'c0000000-0000-0000-0000-000000000003';
insert into auth.users (id, email) values ('eeeeeeee-0000-0000-0000-000000000005', 'mail@example.com');
\set E '''eeeeeeee-0000-0000-0000-000000000005'''
select test.ok((select email from public.profiles where id = :E) = 'mail@example.com' and (select phone from public.profiles where id = :E) is null, 'email sign-up creates profile without phone');
select test.ok(exists (select 1 from public.activity_log where user_id = :E and event = 'signed_up'), 'sign-up is tracked');
set role authenticated; select test.as_user(:E);
update public.profiles set phone = '+919811122233', settings = '{"autoplay_next": true}' where id = :E;
select test.ok((select settings ->> 'autoplay_next' from public.get_my_profile()) = 'true', 'student saves settings and mobile');
select test.throws($$update public.profiles set phone = '12345' where id = 'eeeeeeee-0000-0000-0000-000000000005'$$, 'check', 'invalid mobile rejected');
select test.throws($$update public.profiles set is_blocked = false where id = 'eeeeeeee-0000-0000-0000-000000000005'$$, 'permission denied', 'student cannot unblock self');
insert into public.cart_items (course_id) values ('c0000000-0000-0000-0000-000000000002');
select test.throws($$insert into public.cart_items (course_id) values ('c0000000-0000-0000-0000-000000000003')$$, 'row-level security', 'free course cannot go in cart');
select test.throws($$insert into public.cart_items (user_id, course_id) values ('aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001')$$, 'permission denied', 'cannot fill someone else''s cart');
select public.log_activity('view_course', 'course', 'c0000000-0000-0000-0000-000000000002');
select test.throws($$select public.log_activity('enrolled')$$, 'unknown event', 'app cannot fake server events');
select test.throws($$insert into public.activity_log (user_id, event) values ('eeeeeeee-0000-0000-0000-000000000005', 'enrolled')$$, 'permission denied', 'app cannot write activity directly');
select test.throws($$select * from public.prepare_razorpay_order('eeeeeeee-0000-0000-0000-000000000005', array['c0000000-0000-0000-0000-000000000002']::uuid[])$$, 'permission denied', 'student cannot create orders directly');
select test.throws($$select public.complete_razorpay_order('order_x', 'pay_x')$$, 'permission denied', 'student cannot mark orders paid');
select test.throws($$select public.admin_activity()$$, 'not authorized', 'student cannot read activity feed');
reset role;
set role authenticated; select test.as_user(:A);
select test.ok((select count(*) from public.cart_items) = 0, 'carts are private');
select test.ok(not exists (select 1 from public.activity_log where user_id <> :A), 'activity is private');
reset role;
-- Edge Function path (service role)
set role service_role; select test.as_user(null);
select order_id as oid, amount_paise as amt from public.prepare_razorpay_order(:E, array['c0000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000003']::uuid[]) \gset
select test.ok(:amt = 199900, 'order amount comes from DB prices and skips free courses');
select public.attach_razorpay_order(:'oid', 'order_TEST1');
select test.ok((public.complete_razorpay_order('order_TEST1', 'pay_TEST1') ->> 'status') = 'paid', 'verified payment completes order');
select test.ok((public.complete_razorpay_order('order_TEST1', 'pay_TEST1') ->> 'status') = 'already_paid', 'completion is idempotent');
reset role;
select test.ok(exists (select 1 from public.enrollments where user_id = :E and course_id = 'c0000000-0000-0000-0000-000000000002' and status = 'active' and source = 'purchase'), 'Razorpay payment enrolls student');
select test.ok((select count(*) from public.purchase_requests where user_id = :E and provider = 'razorpay' and status = 'approved') = 1, 'payment recorded for admin');
select test.ok(not exists (select 1 from public.cart_items where user_id = :E), 'cart cleared after payment');
select test.ok((select count(*) from public.activity_log where user_id = :E and event in ('added_to_cart','view_course','payment_succeeded','enrolled')) = 4, 'cart, view, payment and enrollment tracked');
set role service_role; select test.as_user(null);
select test.throws($$select * from public.prepare_razorpay_order('eeeeeeee-0000-0000-0000-000000000005', array['c0000000-0000-0000-0000-000000000002']::uuid[])$$, 'already yours', 'cannot pay twice for an owned course');
reset role;
set role authenticated; select test.as_user(:ADM);
select test.ok((select count(*) from public.admin_activity(:E)) >= 4, 'admin sees student activity');
select test.ok((select status from public.admin_list_orders() limit 1) = 'paid', 'admin sees orders');
select test.ok((public.admin_dashboard_stats() ->> 'online_orders_30d')::int = 1, 'dashboard counts online orders');
reset role;

-- ── Vision boards (migration 11) ──
\set PC '''c0000000-0000-0000-0000-000000000002'''
set role authenticated; select test.as_user(:A);
insert into public.vision_boards (theme_name, start_date, deadline) values ('My Year', '2027-01-01', '2027-12-31') returning id as vb \gset
insert into public.vision_boards (theme_name, start_date, deadline) values ('Second', '2027-01-01', '2027-12-31');
select test.ok((select count(*) from public.vision_boards) = 2, 'free version: student makes several boards');
select test.ok((public.get_vision_board_access() ->> 'unlocked')::boolean, 'free version: downloads open');
update public.vision_boards set is_complete = true where id = :'vb';
select test.throws($$insert into public.vision_boards (theme_name, start_date, deadline) values ('X', '2027-02-01', '2027-01-01')$$, 'check', 'deadline cannot be before start');
select test.throws($$insert into public.vision_boards (user_id, theme_name, start_date, deadline) values ('bbbbbbbb-0000-0000-0000-000000000002', 'X', '2027-01-01', '2027-02-01')$$, 'permission denied', 'cannot create a board for someone else');
select test.throws($$select public.admin_set_vision_board_access(false, null)$$, 'not authorized', 'student cannot change the paid setting');
select test.throws($$select public.admin_vision_board_overview()$$, 'not authorized', 'student cannot read board totals');
select test.throws($$select * from public.vision_board_settings$$, 'permission denied', 'settings table is private');
insert into storage.objects (bucket_id, name) values ('vision-board-photos', 'aaaaaaaa-0000-0000-0000-000000000001/me.jpeg');
select test.throws($$insert into storage.objects (bucket_id, name) values ('vision-board-photos', 'bbbbbbbb-0000-0000-0000-000000000002/x.jpeg')$$, 'row-level security', 'cannot add photos to another folder');
select public.log_activity('vision_board_downloaded', 'vision_board', :'vb', '{"format":"pdf"}');
reset role;
select test.ok((select count(*) from public.activity_log where user_id = :A and event in ('vision_board_created', 'vision_board_downloaded')) = 2, 'board creation and download tracked');
set role authenticated; select test.as_user(:ADM);
select test.ok((select count(*) from public.vision_boards) = 0, 'admin cannot read private boards');
select test.ok((select count(*) from storage.objects where bucket_id = 'vision-board-photos') = 0, 'admin cannot read private board photos');
select test.throws($$select public.admin_set_vision_board_access(true, 'c0000000-0000-0000-0000-000000000003')$$, 'published course with a price', 'a free course cannot sell the maker');
select public.admin_set_vision_board_access(true, :PC, 1);
select test.ok((public.admin_vision_board_overview() ->> 'charging')::boolean, 'admin switches on the paid version');
select test.ok((public.admin_vision_board_overview() ->> 'boards')::int = 1, 'admin sees board totals');
reset role;
set role authenticated; select test.as_user(:B);
select test.ok((select count(*) from public.vision_boards) = 0, 'boards are private');
select test.ok(not (public.get_vision_board_access() ->> 'unlocked')::boolean and (public.get_vision_board_access() ->> 'price_inr')::numeric = 1999, 'paid version: locked, with price');
insert into public.vision_boards (theme_name, start_date, deadline) values ('B1', '2027-01-01', '2027-12-31');
select test.throws($$insert into public.vision_boards (theme_name, start_date, deadline) values ('B2', '2027-01-01', '2027-12-31')$$, 'row-level security', 'paid version: free plan stops at one board');
reset role;
set role authenticated; select test.as_user(:E);
select test.ok((public.get_vision_board_access() ->> 'unlocked')::boolean, 'buyer of the unlock course has the full version');
insert into public.vision_boards (theme_name, start_date, deadline) values ('E1', '2027-01-01', '2027-12-31');
insert into public.vision_boards (theme_name, start_date, deadline) values ('E2', '2027-01-01', '2027-12-31');
select test.ok((select count(*) from public.vision_boards) = 2, 'buyer makes more boards');
reset role;
update public.courses set is_published = false where id = :PC;
set role authenticated; select test.as_user(:B);
select test.ok((public.get_vision_board_access() ->> 'unlocked')::boolean, 'no lock when the unlock course cannot be bought');
reset role;
update public.courses set is_published = true where id = :PC;
set role anon; select test.as_user(null);
select test.throws($$select * from public.vision_boards$$, 'permission denied', 'guests cannot read boards');
select test.throws($$select public.get_vision_board_access()$$, 'permission denied', 'guests cannot check access');
reset role;

\set QUIET 0
select n, case when passed then 'PASS' else 'FAIL' end as result, label, detail from test.results order by n;
select count(*) filter (where passed) as passed, count(*) filter (where not passed) as failed from test.results;
