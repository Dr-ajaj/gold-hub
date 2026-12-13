-- v007: «ملف تسليم محل جديد» (REFERENCE.md §23). One row per shop per wire:
-- done / missing, a short note, last change. Hub only, developer only.
-- Additive: no change to any existing table or to any shop server.

create table public.shop_handoff (
  shop_id text not null references public.shops(id) on delete cascade,
  wire text not null check (wire in (
    'folder', 'server', 'dev_email', 'site', 'firebase',
    'android_key', 'first_release', 'ownership'
  )),
  done boolean not null default false,
  note text not null default '' check (length(note) <= 500),
  updated_at timestamptz not null default now(),
  primary key (shop_id, wire)
);

alter table public.shop_handoff enable row level security;
create policy shop_handoff_dev_all on public.shop_handoff for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
grant select, insert, update, delete on public.shop_handoff to authenticated;
