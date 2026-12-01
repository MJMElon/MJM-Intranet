-- =====================================================================
-- >>> RUN THIS IN THE **MJM INTRANET** DATABASE (briqzyxfxsvulyizzbiu) <<<
-- Supabase dashboard → (Intranet project) → SQL Editor → paste all → Run.
-- =====================================================================
-- Compulsory icons for a Business
--   gw_link_business_shares: one row = this icon (link) is shown in this Business box
--   for everyone in that Business. Members see it and can open it, but cannot move,
--   change or remove it. Only a Super Admin can add or change these (their own icons).
-- Self-contained: needs only gw_groups, gw_group_members, gw_user_links and
-- gw_is_super_admin() (all from the first setup). Safe to run more than once.
-- =====================================================================

create table if not exists public.gw_link_business_shares (
  link_id    uuid not null references public.gw_user_links (id) on delete cascade,
  group_id   uuid not null references public.gw_groups (id) on delete cascade,
  company_id uuid,
  created_at timestamptz not null default now(),
  primary key (link_id, group_id)
);
create index if not exists gw_link_business_shares_group_idx on public.gw_link_business_shares (group_id);
alter table public.gw_link_business_shares enable row level security;
revoke all on public.gw_link_business_shares from anon;
grant select, insert, update, delete on public.gw_link_business_shares to authenticated;

-- Icons other people made compulsory for a Business I am in (Super Admin: every Business)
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
   where l.user_id <> auth.uid()
     and (public.gw_is_super_admin()
          or exists (select 1 from public.gw_group_members gm where gm.group_id = b.group_id and gm.user_id = auth.uid()))
$$;
revoke all on function public.gw_my_biz_link_ids() from public, anon;
grant execute on function public.gw_my_biz_link_ids() to authenticated;

drop policy if exists gw_link_business_shares_select on public.gw_link_business_shares;
create policy gw_link_business_shares_select on public.gw_link_business_shares
  for select to authenticated
  using (
    exists (select 1 from public.gw_user_links l where l.id = link_id and l.user_id = (select auth.uid()))
    or link_id in (select public.gw_my_biz_link_ids())
  );
-- Only a Super Admin, and only on their own icons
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

-- Business members can read the icon itself (name, address, picture); only the owner can change it
drop policy if exists gw_user_links_business on public.gw_user_links;
create policy gw_user_links_business on public.gw_user_links
  for select to authenticated
  using (id in (select public.gw_my_biz_link_ids()));

comment on table public.gw_link_business_shares is '6 Folders · Icon (link) made compulsory in a whole Business box';

-- Update log (only when that table exists)
do $$
begin
  if to_regclass('public.gw_migrations') is not null then
    insert into public.gw_migrations (name) values
      ('20261215100000_gw_link_business_shares'),
      ('20261216100000_gw_link_business_shares_super_only')
    on conflict (name) do nothing;
  end if;
end $$;
notify pgrst, 'reload schema';

-- Check: should say true
select to_regclass('public.gw_link_business_shares') is not null as table_ready;
