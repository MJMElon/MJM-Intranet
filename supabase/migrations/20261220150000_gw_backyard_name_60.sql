-- =====================================================================
-- RUN THIS IN THE MJM INTRANET DATABASE（在 MJM Intranet 的资料库执行）
-- Safe to run more than once（可重复执行）
-- My Backyard：物品名称最多 60 个字（卡片上整个名字都看得到，不会被切掉）
-- =====================================================================
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_item_name_check;
alter table public.gw_backyard_posts drop constraint if exists gw_backyard_posts_item_name_len;
alter table public.gw_backyard_posts add constraint gw_backyard_posts_item_name_len check (char_length(btrim(item_name)) between 1 and 60);
notify pgrst, 'reload schema';
