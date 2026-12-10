-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- My Backyard 并进 Notice Board：
--   1) 申请的类别多一个「Announcement」（category = 'announcement'），有内文（message）
--   2) 申请人可以设定时间：什么时候开始显示（starts_at）、什么时候下架（ends_at，可空白）
--      批准了、时间到了才给大家看；过了下架时间就看不到，gw_backyard_cleanup 会删掉
--   3) gw_backyard_edit 多了内文和时间
-- =====================================================================
alter table public.gw_backyard_posts add column if not exists message text;
alter table public.gw_backyard_posts add column if not exists starts_at timestamptz not null default now();
alter table public.gw_backyard_posts add column if not exists ends_at timestamptz;

alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_category_check;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_category_check check (category in ('for_sale', 'announcement'));
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_message_len;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_message_len check (message is null or char_length(message) <= 1000);
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_ends_after_start;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_ends_after_start check (ends_at is null or ends_at > starts_at);

-- 看：批准了、时间到了、还没下架的给每个人；自己的、HQ contact person、批准的人看全部（卖掉超过 1 天的谁都看不到）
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
      )
    )
  );

drop function if exists public.gw_backyard_edit(uuid, text, text, uuid, text, uuid, text, text[]);
create or replace function public.gw_backyard_edit(
  p_id uuid, p_category text, p_item_name text, p_message text, p_company_id uuid, p_company_name text,
  p_contact_user_id uuid, p_contact_name text, p_photos text[], p_starts_at timestamptz, p_ends_at timestamptz)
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
    message = nullif(btrim(coalesce(p_message, '')), ''),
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
revoke all on function public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz) from public, anon;
grant execute on function public.gw_backyard_edit(uuid, text, text, text, uuid, text, uuid, text, text[], timestamptz, timestamptz) to authenticated;

-- 卖掉超过 1 天的、过了下架时间的：删掉（打开主页时顺便叫）
create or replace function public.gw_backyard_cleanup()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.gw_backyard_posts
  where (sold_at is not null and sold_at <= now() - interval '1 day')
     or (ends_at is not null and ends_at <= now())
$$;

notify pgrst, 'reload schema';
