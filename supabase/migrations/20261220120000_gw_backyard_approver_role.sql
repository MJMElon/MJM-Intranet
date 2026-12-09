-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- 角色多一个功能「Approve My Backyard requests」（gw_roles.can_approve_backyard）：
--   有这个功能的人跟 super_admin 一样：看得到所有申请、可以批准 / 拒绝、可以移除贴文
-- =====================================================================
alter table public.gw_roles add column if not exists can_approve_backyard boolean not null default false;

create or replace function public.gw_can_approve_backyard()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.gw_is_super_admin() or public.gw__my_role_flag('can_approve_backyard')
$$;
revoke all on function public.gw_can_approve_backyard() from public, anon;
grant execute on function public.gw_can_approve_backyard() to authenticated;

drop policy if exists gw_backyard_select on public.gw_backyard_posts;
drop policy if exists gw_backyard_update on public.gw_backyard_posts;
drop policy if exists gw_backyard_delete on public.gw_backyard_posts;
create policy gw_backyard_select on public.gw_backyard_posts
  for select to authenticated
  using (
    (select public.gw_can_approve_backyard())
    or user_id = (select auth.uid())
    or (status = 'approved' and (select public.gw_my_role()) is not null)
  );
create policy gw_backyard_update on public.gw_backyard_posts
  for update to authenticated
  using ((select public.gw_can_approve_backyard()))
  with check ((select public.gw_can_approve_backyard()));
create policy gw_backyard_delete on public.gw_backyard_posts
  for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.gw_can_approve_backyard()));

notify pgrst, 'reload schema';
