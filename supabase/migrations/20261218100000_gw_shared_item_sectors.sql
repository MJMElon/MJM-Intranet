-- =====================================================================
-- >>> RUN THIS IN THE **MJM INTRANET** DATABASE (briqzyxfxsvulyizzbiu) <<<
-- Supabase dashboard → (Intranet project) → SQL Editor → paste all → Run.
-- Safe to run more than once.
-- =====================================================================
-- Master Manage → Business & Module: icons and folders shown to a whole Business
-- appear like modules, can be dragged into a Sector, and Super Admin can edit them.
--   1. sector_id on gw_link_business_shares / gw_folder_business_shares
--      (which Sector column the icon / folder sits in for that Business; empty = No sector)
--   2. Super Admin may change / remove these share rows (move to a Sector, stop showing in a Business)
--   3. Super Admin may edit an icon (name, address) or a folder (name) that is shown to a Business,
--      even when someone else added it
-- Needs: gw_sectors, gw_link_business_shares, gw_folder_business_shares (earlier updates).
-- =====================================================================

alter table public.gw_link_business_shares
  add column if not exists sector_id uuid references public.gw_sectors (id) on delete set null;
alter table public.gw_folder_business_shares
  add column if not exists sector_id uuid references public.gw_sectors (id) on delete set null;

-- 2. Super Admin: move to a Sector / stop showing in a Business
drop policy if exists gw_link_business_shares_admin on public.gw_link_business_shares;
create policy gw_link_business_shares_admin on public.gw_link_business_shares
  for all to authenticated
  using ((select public.gw_is_super_admin()))
  with check ((select public.gw_is_super_admin()));
drop policy if exists gw_folder_business_shares_admin on public.gw_folder_business_shares;
create policy gw_folder_business_shares_admin on public.gw_folder_business_shares
  for all to authenticated
  using ((select public.gw_is_super_admin()))
  with check ((select public.gw_is_super_admin()));

-- 3. Super Admin: edit an icon / folder that is shown to a Business
--    (the lists come from helper functions, so the table rules don't look at each other in a loop)
create or replace function public.gw_biz_shared_link_ids()
returns setof uuid
language sql stable security definer set search_path = ''
as $$ select distinct b.link_id from public.gw_link_business_shares b $$;
create or replace function public.gw_biz_shared_folder_ids()
returns setof uuid
language sql stable security definer set search_path = ''
as $$ select distinct b.folder_id from public.gw_folder_business_shares b $$;
revoke all on function public.gw_biz_shared_link_ids(), public.gw_biz_shared_folder_ids() from public, anon;
grant execute on function public.gw_biz_shared_link_ids(), public.gw_biz_shared_folder_ids() to authenticated;

drop policy if exists gw_user_links_admin_edit on public.gw_user_links;
create policy gw_user_links_admin_edit on public.gw_user_links
  for update to authenticated
  using ((select public.gw_is_super_admin()) and id in (select public.gw_biz_shared_link_ids()))
  with check ((select public.gw_is_super_admin()));
drop policy if exists gw_user_folders_admin_edit on public.gw_user_folders;
create policy gw_user_folders_admin_edit on public.gw_user_folders
  for update to authenticated
  using ((select public.gw_is_super_admin()) and id in (select public.gw_biz_shared_folder_ids()))
  with check ((select public.gw_is_super_admin()));

do $$
begin
  if to_regclass('public.gw_migrations') is not null then
    insert into public.gw_migrations (name) values ('20261218100000_gw_shared_item_sectors') on conflict (name) do nothing;
  end if;
end $$;
notify pgrst, 'reload schema';

-- Check: both should say true
select exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'gw_link_business_shares' and column_name = 'sector_id') as icon_sectors_ready,
       exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'gw_folder_business_shares' and column_name = 'sector_id') as folder_sectors_ready;
