-- =====================================================================
-- >>> RUN THIS IN THE **MJM INTRANET** DATABASE (briqzyxfxsvulyizzbiu) <<<
-- Supabase dashboard → (Intranet project) → SQL Editor → paste all → Run.
-- =====================================================================
-- Compulsory icons for a Business
--   gw_link_business_shares: one row = this icon (link) is shown in this Business box
--   for everyone in that Business (or only in one of its companies, when company_id is set).
--   Members see it and can open it, but cannot move it out, change or remove it.
--   Only the person who added the icon can change this; they can only pick a Business
--   they are in (Super Admin: any Business). Same rule as sharing a folder with a Business.
-- Safe to run more than once.
-- =====================================================================

create table if not exists public.gw_link_business_shares (
  link_id    uuid not null references public.gw_user_links (id) on delete cascade,
  group_id   uuid not null references public.gw_groups (id) on delete cascade,
  company_id uuid,
  created_at timestamptz not null default now(),
  primary key (link_id, group_id),
  foreign key (group_id, company_id) references public.gw_business_companies (group_id, company_id) on delete cascade
);
create index if not exists gw_link_business_shares_group_idx on public.gw_link_business_shares (group_id);
alter table public.gw_link_business_shares enable row level security;
revoke all on public.gw_link_business_shares from anon;
grant select, insert, update, delete on public.gw_link_business_shares to authenticated;

-- Icons other people made compulsory for a Business I am in
create or replace function public.gw_my_biz_link_ids()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select b.link_id
    from public.gw_link_business_shares b
    join public.gw_user_links l on l.id = b.link_id
   where l.user_id <> auth.uid() and public.gw__biz_share_covers_me(b.group_id, b.company_id)
$$;
revoke all on function public.gw_my_biz_link_ids() from public, anon;
grant execute on function public.gw_my_biz_link_ids() to authenticated;

-- Who can see / change which Business an icon is compulsory for
drop policy if exists gw_link_business_shares_select on public.gw_link_business_shares;
create policy gw_link_business_shares_select on public.gw_link_business_shares
  for select to authenticated
  using (
    exists (select 1 from public.gw_user_links l where l.id = link_id and l.user_id = (select auth.uid()))
    or link_id in (select public.gw_my_biz_link_ids())
  );
drop policy if exists gw_link_business_shares_write on public.gw_link_business_shares;
create policy gw_link_business_shares_write on public.gw_link_business_shares
  for all to authenticated
  using (exists (select 1 from public.gw_user_links l where l.id = link_id and l.user_id = (select auth.uid())))
  with check (
    exists (select 1 from public.gw_user_links l where l.id = link_id and l.user_id = (select auth.uid()))
    and (select public.gw__in_business(group_id))
  );

-- Business members can read the icon itself (name, address, picture); only the owner can change it
drop policy if exists gw_user_links_business on public.gw_user_links;
create policy gw_user_links_business on public.gw_user_links
  for select to authenticated
  using (id in (select public.gw_my_biz_link_ids()));

comment on table public.gw_link_business_shares is '6 Folders · Icon (link) made compulsory in a whole Business box (or one of its companies)';

insert into public.gw_migrations (name) values ('20261215100000_gw_link_business_shares') on conflict (name) do nothing;
notify pgrst, 'reload schema';

-- Check: which icons are compulsory for which Business
select l.name as icon, g.name as business, p.email as added_by
  from public.gw_link_business_shares b
  join public.gw_user_links l on l.id = b.link_id
  join public.gw_groups g on g.id = b.group_id
  left join public.gw_profiles p on p.id = l.user_id
 order by g.name, l.name;
