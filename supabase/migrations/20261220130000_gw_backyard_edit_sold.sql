-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- My Backyard：
--   1) HQ contact person 从用户名单挑（contact_user_id）：gw_backyard_people(搜寻字) 给名字 + email
--   2) 修改贴文：贴文的人、HQ contact person、有「Approve My Backyard requests」的角色、super_admin
--      （gw_backyard_edit；照片只能是原本就在贴文里的、或自己刚上传的）
--   3) Mark as sold（sold_at）：显示 SOLD，1 天后自动删除
--      （没有 pg_cron：过了 1 天就看不到；每次有人打开 My Backyard 时 gw_backyard_cleanup 把它删掉）
-- =====================================================================
alter table public.gw_backyard_posts add column if not exists contact_user_id uuid references public.gw_profiles (id) on delete set null;
alter table public.gw_backyard_posts add column if not exists sold_at timestamptz;
alter table public.gw_backyard_posts add column if not exists updated_at timestamptz;

-- 卖掉超过 1 天的：谁都看不到（就算还没被删）
drop policy if exists gw_backyard_select on public.gw_backyard_posts;
create policy gw_backyard_select on public.gw_backyard_posts
  for select to authenticated
  using (
    (sold_at is null or sold_at > now() - interval '1 day')
    and (
      (select public.gw_can_approve_backyard())
      or user_id = (select auth.uid())
      or (status = 'approved' and (select public.gw_my_role()) is not null)
    )
  );

-- 能不能改这则贴文
create or replace function public.gw_backyard_can_edit(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.gw_can_approve_backyard() or exists (
    select 1 from public.gw_backyard_posts p
    where p.id = p_id
      and public.gw_my_role() is not null
      and (p.user_id = auth.uid() or p.contact_user_id = auth.uid())
  )
$$;

-- 挑 HQ contact person：启用中的用户，名字或 email 有这几个字
create or replace function public.gw_backyard_people(p_q text)
returns table (id uuid, full_name text, email text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.full_name, p.email
  from public.gw_profiles p
  where public.gw_my_role() is not null
    and p.status = 'active'
    and coalesce(p.pending_approval, false) = false
    and char_length(btrim(coalesce(p_q, ''))) >= 1
    and (p.full_name ilike '%' || btrim(p_q) || '%' or p.email ilike '%' || btrim(p_q) || '%')
  order by p.full_name nulls last
  limit 20
$$;

-- 修改贴文
create or replace function public.gw_backyard_edit(
  p_id uuid, p_category text, p_item_name text, p_company_id uuid, p_company_name text,
  p_contact_user_id uuid, p_contact_name text, p_photos text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare old_photos text[];
begin
  if not public.gw_backyard_can_edit(p_id) then raise exception 'not allowed'; end if;
  select photos into old_photos from public.gw_backyard_posts where id = p_id;
  if old_photos is null then raise exception 'not found'; end if;
  if exists (
    select 1 from unnest(coalesce(p_photos, '{}')) ph
    where not (ph = any (old_photos))
      and ph not like '%/storage/v1/object/public/link-icons/' || auth.uid()::text || '/%'
  ) then raise exception 'bad photo'; end if;
  update public.gw_backyard_posts set
    category = p_category,
    item_name = btrim(p_item_name),
    company_id = p_company_id,
    company_name = p_company_name,
    contact_user_id = p_contact_user_id,
    contact_name = nullif(btrim(coalesce(p_contact_name, '')), ''),
    photos = coalesce(p_photos, '{}'),
    updated_at = now()
  where id = p_id;
end $$;

-- 卖掉了 / 还没卖（按错时可以改回来）
create or replace function public.gw_backyard_mark_sold(p_id uuid, p_sold boolean)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare t timestamptz;
begin
  if not public.gw_backyard_can_edit(p_id) then raise exception 'not allowed'; end if;
  update public.gw_backyard_posts
    set sold_at = case when p_sold then now() else null end, updated_at = now()
    where id = p_id and status = 'approved'
    returning sold_at into t;
  return t;
end $$;

-- 卖掉超过 1 天的删掉（打开 My Backyard 时顺便叫）
create or replace function public.gw_backyard_cleanup()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.gw_backyard_posts where sold_at is not null and sold_at <= now() - interval '1 day'
$$;

revoke all on function public.gw_backyard_can_edit(uuid) from public, anon;
revoke all on function public.gw_backyard_people(text) from public, anon;
revoke all on function public.gw_backyard_edit(uuid, text, text, uuid, text, uuid, text, text[]) from public, anon;
revoke all on function public.gw_backyard_mark_sold(uuid, boolean) from public, anon;
revoke all on function public.gw_backyard_cleanup() from public, anon;
grant execute on function public.gw_backyard_can_edit(uuid) to authenticated;
grant execute on function public.gw_backyard_people(text) to authenticated;
grant execute on function public.gw_backyard_edit(uuid, text, text, uuid, text, uuid, text, text[]) to authenticated;
grant execute on function public.gw_backyard_mark_sold(uuid, boolean) to authenticated;
grant execute on function public.gw_backyard_cleanup() to authenticated;

notify pgrst, 'reload schema';
