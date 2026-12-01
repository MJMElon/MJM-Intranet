-- =====================================================================
-- >>> RUN THIS IN THE **MJM INTRANET** DATABASE (briqzyxfxsvulyizzbiu) <<<
-- Supabase dashboard → (Intranet project) → SQL Editor → paste all → Run.
-- Needs 20261215100000_gw_link_business_shares. Safe to run more than once.
-- =====================================================================
-- Compulsory icons for a Business: only a Super Admin can add or change them
-- (before: anyone, for a Business they are in).
-- =====================================================================

drop policy if exists gw_link_business_shares_write on public.gw_link_business_shares;
create policy gw_link_business_shares_write on public.gw_link_business_shares
  for all to authenticated
  using (
    (select public.gw_is_super_admin())
    and exists (select 1 from public.gw_user_links l where l.id = link_id and l.user_id = (select auth.uid()))
  )
  with check (
    (select public.gw_is_super_admin())
    and exists (select 1 from public.gw_user_links l where l.id = link_id and l.user_id = (select auth.uid()))
  );

insert into public.gw_migrations (name) values ('20261216100000_gw_link_business_shares_super_only') on conflict (name) do nothing;
notify pgrst, 'reload schema';

-- Check: should show 1 row for each (table ready, rule updated)
select (to_regclass('public.gw_link_business_shares') is not null) as table_ready,
       (select count(*) from pg_policies where tablename = 'gw_link_business_shares') as rules;
