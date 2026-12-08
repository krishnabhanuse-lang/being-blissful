-- BEING BLISSFUL™ — Realtime. RLS still applies to every change event.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table
      public.messages, public.conversation_members, public.notifications, public.community_posts;
  end if;
end $$;
