-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- Notice Board 申请的 Announcement 可以勾「Important」（level = 'warning'，跟公告一样黄色显示）
-- =====================================================================
alter table public.gw_backyard_posts add column if not exists level text not null default 'info';
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_level_check;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_level_check check (level in ('info', 'warning'));

drop function if exists public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz, uuid);
create or replace function public.gw_backyard_edit(
  p_id uuid, p_category text, p_item_name text, p_message text, p_company_id uuid, p_company_name text,
  p_contact_user_id uuid, p_contact_name text, p_photos text[], p_starts_at timestamptz, p_ends_at timestamptz,
  p_group_id uuid default null, p_level text default null)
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
    level = coalesce(p_level, level),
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
revoke all on function public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz, uuid, text) from public, anon;
grant execute on function public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz, uuid, text) to authenticated;

notify pgrst, 'reload schema';
