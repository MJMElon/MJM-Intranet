-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
--
-- My Backyard（Notice Board 旁边的第二个分页）：
--   任何用户都可以申请贴一则「Things for sale」（东西名称、最多 4 张照片、哪家 Company）
--   申请先是 pending：只有申请人自己（和 super_admin）看得到
--   super_admin 批准后（approved）才在 My Backyard 给所有人看；也可以拒绝（rejected）
--   申请人可以删除自己的贴文（例如卖掉了）；super_admin 可以删除任何一则
-- 照片放在 link-icons（公开 bucket、自己的资料夹），这里只存网址
-- =====================================================================

create table if not exists public.gw_backyard_posts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.gw_profiles (id) on delete cascade,
  poster_name text,
  category text not null default 'for_sale' check (category in ('for_sale')),
  item_name text not null check (char_length(btrim(item_name)) between 1 and 120),
  company_id uuid references public.gw_companies (id) on delete set null,
  company_name text,
  photos text[] not null default '{}' check (cardinality(photos) <= 4),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references public.gw_profiles (id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists gw_backyard_posts_status_idx on public.gw_backyard_posts (status, created_at desc);
create index if not exists gw_backyard_posts_user_idx on public.gw_backyard_posts (user_id);

alter table public.gw_backyard_posts enable row level security;

drop policy if exists gw_backyard_select on public.gw_backyard_posts;
drop policy if exists gw_backyard_insert on public.gw_backyard_posts;
drop policy if exists gw_backyard_update on public.gw_backyard_posts;
drop policy if exists gw_backyard_delete on public.gw_backyard_posts;

-- 看：批准了的给每个启用中的用户；自己的（任何状态）；super_admin 全部
create policy gw_backyard_select on public.gw_backyard_posts
  for select to authenticated
  using (
    (select public.gw_is_super_admin())
    or user_id = (select auth.uid())
    or (status = 'approved' and (select public.gw_my_role()) is not null)
  );

-- 申请：只能用自己的名字、只能是 pending、照片只能是自己资料夹里的
create policy gw_backyard_insert on public.gw_backyard_posts
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and (select public.gw_my_role()) is not null
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
    and not exists (
      select 1 from unnest(photos) ph
      where ph not like '%/storage/v1/object/public/link-icons/' || (select auth.uid())::text || '/%'
    )
  );

-- 批准 / 拒绝：只有 super_admin
create policy gw_backyard_update on public.gw_backyard_posts
  for update to authenticated
  using ((select public.gw_is_super_admin()))
  with check ((select public.gw_is_super_admin()));

-- 删除：自己的、或 super_admin
create policy gw_backyard_delete on public.gw_backyard_posts
  for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.gw_is_super_admin()));

revoke all on public.gw_backyard_posts from anon;
grant select, insert, update, delete on public.gw_backyard_posts to authenticated;

notify pgrst, 'reload schema';
