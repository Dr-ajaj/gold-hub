-- v017: a voice clip on a shop note, and «الزيارات» (when the owner visited a
-- shop and what it asked for). Same rule as every table: the team reads, an
-- admin writes, and not while read-only mode is on.
alter table public.shop_notes
  add column if not exists audio text,      -- base64, about a minute at most
  add column if not exists audio_mime text;
alter table public.shop_notes drop constraint if exists shop_notes_audio_len;
alter table public.shop_notes add constraint shop_notes_audio_len
  check (audio is null or length(audio) <= 2000000);

create table public.shop_visits (
  id bigint generated always as identity primary key,
  shop_id text not null references public.shops(id) on delete cascade,
  visited_on date not null default current_date,
  request text not null default '' check (length(request) <= 2000),
  done boolean not null default false,
  created_at timestamptz not null default now()
);
create index shop_visits_shop_idx on public.shop_visits (shop_id, visited_on desc);
alter table public.shop_visits enable row level security;
create policy shop_visits_read on public.shop_visits for select to authenticated using (private.is_developer());
create policy shop_visits_ins on public.shop_visits for insert to authenticated with check (private.can_write());
create policy shop_visits_upd on public.shop_visits for update to authenticated using (private.can_write()) with check (private.can_write());
create policy shop_visits_del on public.shop_visits for delete to authenticated using (private.can_write());
grant select, insert, update, delete on public.shop_visits to authenticated;
