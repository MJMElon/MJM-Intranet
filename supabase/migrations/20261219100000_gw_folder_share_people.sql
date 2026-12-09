-- =====================================================================
-- >>> RUN THIS IN THE **MJM INTRANET** DATABASE <<<
-- >>> Supabase project briqzyxfxsvulyizzbiu                          <<<
-- Safe to run more than once. Read-only: adds one function, changes no data.
-- =====================================================================
-- Share window of a folder (owner only): the people list also says who
-- already has the folder through a Business share (they show ticked, with
-- the Business name), so the owner sees that "share with HQ" = everyone in HQ.
--
--   gw_folder_share_people(folder) → id, full_name, email,
--     biz_role  ('view' | 'edit' | null)  what the Business share gives them
--     biz_names (text)                    the Business(es) that give it
--   Everyone the owner could share with (colleagues in the owner's
--   Businesses) plus everyone a Business share already covers.
--   Who a Business share covers is the same rule the folder access uses
--   (gw__biz_share_covers_me): a member of that Business, and of its
--   company when the share names one.
-- =====================================================================

create or replace function public.gw_folder_share_people(p_folder uuid)
returns table (id uuid, full_name text, email text, biz_role text, biz_names text)
language sql
stable
security definer
set search_path = ''
as $$
  with mine as (
    select f.id from public.gw_user_folders f
     where f.id = p_folder and (f.user_id = auth.uid() or public.gw_is_super_admin())
  ),
  covered as (
    select gm.user_id,
           max(case when b.role = 'edit' then 2 else 1 end) as r,
           string_agg(distinct g.name, ', ') as names
      from mine
      join public.gw_folder_business_shares b on b.folder_id = mine.id
      join public.gw_groups g on g.id = b.group_id
      join public.gw_group_members gm on gm.group_id = b.group_id
     where b.company_id is null
        or exists (select 1 from public.gw_member_companies mc
                    where mc.group_id = b.group_id and mc.company_id = b.company_id and mc.user_id = gm.user_id)
     group by gm.user_id
  ),
  people as (
    select gm.user_id from public.gw_group_members gm
     where gm.group_id in (select g.group_id from public.gw_group_members g where g.user_id = auth.uid())
    union
    select c.user_id from covered c
  )
  select p.id, p.full_name, p.email,
         case c.r when 2 then 'edit' when 1 then 'view' end as biz_role,
         c.names as biz_names
    from people x
    join public.gw_profiles p on p.id = x.user_id
    left join covered c on c.user_id = p.id
   where p.status = 'active' and p.id <> auth.uid()
     and exists (select 1 from mine)
   order by p.full_name
$$;

revoke all on function public.gw_folder_share_people(uuid) from public, anon;
grant execute on function public.gw_folder_share_people(uuid) to authenticated;

notify pgrst, 'reload schema';
