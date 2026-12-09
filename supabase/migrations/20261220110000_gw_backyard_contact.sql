-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- My Backyard：每则贴文多一个「HQ contact person」（联络人名字）
-- =====================================================================
alter table public.gw_backyard_posts add column if not exists contact_name text;
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_contact_name_len;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_contact_name_len check (contact_name is null or char_length(contact_name) <= 80);
notify pgrst, 'reload schema';
