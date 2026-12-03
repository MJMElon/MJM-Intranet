-- =====================================================================
-- >>> RUN THIS IN THE **MJM INTRANET** DATABASE (briqzyxfxsvulyizzbiu) <<<
-- Supabase dashboard → (Intranet project) → SQL Editor → paste all → Run.
-- Safe to run more than once.
-- =====================================================================
-- FAQ module (page faq.html inside the Intranet)
--   gw_faq_entries: one row = one FAQ (question + answer), Memo, Flow or SOP,
--   with a topic and attached files (stored in the private bucket faq-files).
--   Who sees it:  everyone who has the FAQ module (given like any other module:
--                 Admin → Modules / Business), and Super Admin.
--   Who edits it: Super Admin, the FAQ module's admins and its lead.
-- =====================================================================

-- The module itself (opens the FAQ page of this Intranet in the same tab)
insert into public.gw_modules (code, name, icon, url, description, category, access_level, open_mode, sort_order, kind, is_active)
values ('FAQ', 'FAQ', 'book-open', 'https://mjm.opispro.com/faq', 'Questions & answers, memos, flows and SOPs', 'General', 1, 'same_tab', 30, 'system', true)
on conflict (code) do nothing;

create table if not exists public.gw_faq_entries (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null default 'faq' check (kind in ('faq', 'memo', 'flow', 'sop')),
  title       text not null check (char_length(title) between 1 and 300),
  body        text not null default '' check (char_length(body) <= 20000),
  topic       text check (char_length(topic) <= 60),
  attachments jsonb not null default '[]'::jsonb check (jsonb_typeof(attachments) = 'array'),
  created_by  uuid references auth.users (id) on delete set null,
  updated_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists gw_faq_entries_updated_idx on public.gw_faq_entries (updated_at desc);
alter table public.gw_faq_entries enable row level security;
revoke all on public.gw_faq_entries from anon;
grant select, insert, update, delete on public.gw_faq_entries to authenticated;

-- May I read / edit the FAQ?
create or replace function public.gw_faq_can_read()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.gw_is_super_admin()
      or exists (select 1 from public.gw_modules m
                  where m.code = 'FAQ' and m.id in (select public.gw_my_module_ids()))
$$;
create or replace function public.gw_faq_can_edit()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.gw_is_super_admin()
      or exists (select 1 from public.gw_modules m
                  where m.code = 'FAQ'
                    and (m.id in (select public.gw_my_admin_module_ids())
                         or exists (select 1 from public.gw_group_modules gx where gx.module_id = m.id and gx.lead_user_id = auth.uid())))
$$;
revoke all on function public.gw_faq_can_read(), public.gw_faq_can_edit() from public, anon;
grant execute on function public.gw_faq_can_read(), public.gw_faq_can_edit() to authenticated;

drop policy if exists gw_faq_entries_read on public.gw_faq_entries;
create policy gw_faq_entries_read on public.gw_faq_entries
  for select to authenticated using ((select public.gw_faq_can_read()));
drop policy if exists gw_faq_entries_write on public.gw_faq_entries;
create policy gw_faq_entries_write on public.gw_faq_entries
  for all to authenticated
  using ((select public.gw_faq_can_edit()))
  with check ((select public.gw_faq_can_edit()));

-- Who / when: filled in by the database (not trusted from the page)
create or replace function public.gw_faq_stamp()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  if tg_op = 'INSERT' then
    new.created_at := now();
    new.created_by := auth.uid();
  else
    new.created_at := old.created_at;
    new.created_by := old.created_by;
  end if;
  return new;
end $$;
drop trigger if exists gw_faq_entries_stamp on public.gw_faq_entries;
create trigger gw_faq_entries_stamp before insert or update on public.gw_faq_entries
  for each row execute function public.gw_faq_stamp();

-- Attached files: private bucket, max 25 MB a file; read = FAQ readers, upload / delete = FAQ editors
insert into storage.buckets (id, name, public, file_size_limit)
values ('faq-files', 'faq-files', false, 26214400)
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

drop policy if exists "faq files read" on storage.objects;
create policy "faq files read" on storage.objects
  for select to authenticated
  using (bucket_id = 'faq-files' and (select public.gw_faq_can_read()));
drop policy if exists "faq files write" on storage.objects;
create policy "faq files write" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'faq-files' and (select public.gw_faq_can_edit()));
drop policy if exists "faq files change" on storage.objects;
create policy "faq files change" on storage.objects
  for update to authenticated
  using (bucket_id = 'faq-files' and (select public.gw_faq_can_edit()))
  with check (bucket_id = 'faq-files' and (select public.gw_faq_can_edit()));
drop policy if exists "faq files delete" on storage.objects;
create policy "faq files delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'faq-files' and (select public.gw_faq_can_edit()));

comment on table public.gw_faq_entries is '7 FAQ · Questions & answers, memos, flows and SOPs (FAQ module, faq.html)';

do $$
begin
  if to_regclass('public.gw_migrations') is not null then
    insert into public.gw_migrations (name) values ('20261217100000_gw_faq') on conflict (name) do nothing;
  end if;
end $$;
notify pgrst, 'reload schema';

-- Check: the module and the table
select code, name, url, open_mode from public.gw_modules where code = 'FAQ';
select to_regclass('public.gw_faq_entries') is not null as faq_table_ready;
