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
