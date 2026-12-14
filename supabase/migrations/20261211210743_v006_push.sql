-- v006 (2026-12-12): push notifications (Firebase project gold-hub-cbbb5 on the
-- hub's Google account). Edge function `push` sends through FCM HTTP v1.
-- push_devices: the developer's phones/browsers (hub app saves its token).
-- push_shop_keys: per-shop secret hash; the shop's database trigger sends the
-- secret (kept in the shop's Vault), the hub stores only its sha256.
create table if not exists public.push_devices (
  token text primary key check (length(token) between 20 and 4096),
  platform text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.push_devices enable row level security;
create policy push_devices_dev on public.push_devices for all to authenticated
  using (private.is_developer()) with check (private.is_developer());

create table if not exists public.push_shop_keys (
  shop_id text primary key references public.shops(id) on delete cascade,
  secret_hash text not null check (secret_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now()
);
alter table public.push_shop_keys enable row level security;
create policy push_keys_dev on public.push_shop_keys for all to authenticated
  using (private.is_developer()) with check (private.is_developer());

create table if not exists public.push_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  shop_id text,
  direction text,
  sent integer not null default 0,
  failed integer not null default 0,
  error text
);
alter table public.push_log enable row level security;
create policy push_log_dev on public.push_log for select to authenticated using (private.is_developer());
