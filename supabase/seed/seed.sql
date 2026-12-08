-- Demo catalogue for local/testing projects only (no users). Safe to skip in production.
insert into public.courses (id, slug, title, subtitle, description, price_inr, is_published, payment_instructions, sort_order) values
  ('11111111-1111-1111-1111-111111111111', 'one-foundation', 'One Foundation Workshop',
   'Begin your blissful journey', 'A starter programme to build daily inner peace.', 0, true, null, 1),
  ('22222222-2222-2222-2222-222222222222', 'abundance-mastery', 'Abundance Mastery',
   'Unlock your potential', 'An in-depth programme on mindset and abundance.', 4999, true,
   'Pay via UPI to your-upi-id@bank, then upload the screenshot and UTR number.', 2)
on conflict (id) do nothing;
update public.courses set is_free = true where id = '11111111-1111-1111-1111-111111111111';
insert into public.modules (id, course_id, title, sort_order) values
  ('11111111-0000-0000-0000-00000000000a', '11111111-1111-1111-1111-111111111111', 'Getting Started', 1),
  ('22222222-0000-0000-0000-00000000000a', '22222222-2222-2222-2222-222222222222', 'Foundations', 1)
on conflict (id) do nothing;
insert into public.topics (id, module_id, title, sort_order) values
  ('11111111-0000-0000-0000-0000000000a1', '11111111-0000-0000-0000-00000000000a', 'Welcome', 1),
  ('22222222-0000-0000-0000-0000000000a1', '22222222-0000-0000-0000-00000000000a', 'Mindset', 1)
on conflict (id) do nothing;
-- Replace vimeo_video_id values with IDs from your Vimeo library.
insert into public.lessons (topic_id, title, description, vimeo_video_id, is_preview, sort_order) values
  ('11111111-0000-0000-0000-0000000000a1', 'Welcome to BEING BLISSFUL™', 'Start here.', '76979871', true, 1),
  ('22222222-0000-0000-0000-0000000000a1', 'The Abundance Mindset', 'Core principles.', '76979871', false, 1);
insert into public.announcements (title, body) values
  ('Welcome to BEING BLISSFUL™', 'Our new app is live. Explore courses and join the community!');
