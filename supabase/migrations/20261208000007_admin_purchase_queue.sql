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
