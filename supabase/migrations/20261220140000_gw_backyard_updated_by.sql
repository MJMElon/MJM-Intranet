-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- My Backyard：记下最后是谁改的（updated_by / updated_by_name），修改视窗里显示「Last updated by 名字」
-- =====================================================================
alter table public.gw_backyard_posts add column if not exists updated_by uuid references public.gw_profiles (id) on delete set null;
alter table public.gw_backyard_posts add column if not exists updated_by_name text;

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
    updated_at = now(),
    updated_by = auth.uid(),
    updated_by_name = (select coalesce(pr.full_name, pr.email) from public.gw_profiles pr where pr.id = auth.uid())
  where id = p_id;
end $$;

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
    set sold_at = case when p_sold then now() else null end,
        updated_at = now(),
        updated_by = auth.uid(),
        updated_by_name = (select coalesce(pr.full_name, pr.email) from public.gw_profiles pr where pr.id = auth.uid())
    where id = p_id and status = 'approved'
    returning sold_at into t;
  return t;
end $$;

notify pgrst, 'reload schema';
