-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- Notice Board 申请的 Announcement：只有内文 + 要贴给哪个 Business（group_id）
--   不用标题、照片、Company、HQ contact person
--   Business 只能选自己是成员的；批准后只有那个 Business 的成员看得到（跟公告一样）
--   Things for sale 照旧（物品名称、照片、Company、联络人；大家都看得到）
-- =====================================================================
alter table public.gw_backyard_posts add column if not exists group_id uuid references public.gw_groups (id) on delete cascade;
alter table public.gw_backyard_posts alter column item_name drop not null;

alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_item_name_len;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_item_name_len check (item_name is null or char_length(btrim(item_name)) between 1 and 60);
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_kind_fields;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_kind_fields check (
  (category = 'for_sale' and item_name is not null)
  or (category = 'announcement' and message is not null and group_id is not null)
);

-- 我是不是这个 Business 的成员
create or replace function public.gw_is_group_member(p_group uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.gw_group_members gm where gm.group_id = p_group and gm.user_id = auth.uid())
$$;
revoke all on function public.gw_is_group_member(uuid) from public, anon;
grant execute on function public.gw_is_group_member(uuid) to authenticated;

drop policy if exists gw_backyard_select on public.gw_backyard_posts;
create policy gw_backyard_select on public.gw_backyard_posts
  for select to authenticated
  using (
    (sold_at is null or sold_at > now() - interval '1 day')
    and (
      (select public.gw_can_approve_backyard())
      or user_id = (select auth.uid())
      or contact_user_id = (select auth.uid())
      or (
        status = 'approved'
        and starts_at <= now()
        and (ends_at is null or ends_at > now())
        and (select public.gw_my_role()) is not null
        and (group_id is null or public.gw_is_group_member(group_id))
      )
    )
  );

drop policy if exists gw_backyard_insert on public.gw_backyard_posts;
create policy gw_backyard_insert on public.gw_backyard_posts
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and (select public.gw_my_role()) is not null
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
    and (group_id is null or public.gw_is_group_member(group_id))
    and not exists (
      select 1 from unnest(photos) ph
      where ph not like '%/storage/v1/object/public/link-icons/' || (select auth.uid())::text || '/%'
    )
  );

drop function if exists public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz);
create or replace function public.gw_backyard_edit(
  p_id uuid, p_category text, p_item_name text, p_message text, p_company_id uuid, p_company_name text,
  p_contact_user_id uuid, p_contact_name text, p_photos text[], p_starts_at timestamptz, p_ends_at timestamptz,
  p_group_id uuid default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare old_photos text[]; old_group uuid;
begin
  if not public.gw_backyard_can_edit(p_id) then raise exception 'not allowed'; end if;
  select photos, group_id into old_photos, old_group from public.gw_backyard_posts where id = p_id;
  if old_photos is null then raise exception 'not found'; end if;
  -- 换 Business：只能换到自己是成员的（批准的人可以保留原本的）
  if p_group_id is not null and p_group_id is distinct from old_group and not public.gw_is_group_member(p_group_id) then
    raise exception 'not a member of that business';
  end if;
  if exists (
    select 1 from unnest(coalesce(p_photos, '{}')) ph
    where not (ph = any (old_photos))
      and ph not like '%/storage/v1/object/public/link-icons/' || auth.uid()::text || '/%'
  ) then raise exception 'bad photo'; end if;
  update public.gw_backyard_posts set
    category = p_category,
    item_name = nullif(btrim(coalesce(p_item_name, '')), ''),
    message = nullif(btrim(coalesce(p_message, '')), ''),
    group_id = p_group_id,
    company_id = p_company_id,
    company_name = p_company_name,
    contact_user_id = p_contact_user_id,
    contact_name = nullif(btrim(coalesce(p_contact_name, '')), ''),
    photos = coalesce(p_photos, '{}'),
    starts_at = coalesce(p_starts_at, starts_at),
    ends_at = p_ends_at,
    updated_at = now(),
    updated_by = auth.uid(),
    updated_by_name = (select coalesce(pr.full_name, pr.email) from public.gw_profiles pr where pr.id = auth.uid())
  where id = p_id;
end $$;
revoke all on function public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz, uuid) from public, anon;
grant execute on function public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz, uuid) to authenticated;

notify pgrst, 'reload schema';
