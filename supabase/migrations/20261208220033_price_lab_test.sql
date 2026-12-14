-- Applied live on 2026-12-08 (copied exactly from the live migration history).
create schema if not exists price_lab;
revoke all on schema price_lab from anon, authenticated;
create table price_lab.shops (id uuid primary key default gen_random_uuid(), name_ar text not null, customer_no integer not null unique, created_at timestamptz not null default now());
create table price_lab.members (id uuid primary key default gen_random_uuid(), shop_id uuid not null references price_lab.shops(id) on delete cascade, user_id uuid references auth.users(id) on delete set null, email text not null, role text not null check (role in ('owner','manager','sales','viewer')), active boolean not null default true, created_at timestamptz not null default now());
create table price_lab.shop_settings (shop_id uuid not null references price_lab.shops(id) on delete cascade, key text not null, value jsonb, primary key (shop_id, key));
create table price_lab.price_snapshots (id uuid primary key default gen_random_uuid(), shop_id uuid not null references price_lab.shops(id) on delete cascade, taken_at timestamptz not null default now(), source text not null check (source in ('sp_today','telegram','manual')), gold jsonb not null default '{}'::jsonb, usd_buy numeric, usd_sell numeric);
create index on price_lab.price_snapshots (shop_id, taken_at desc);
create table price_lab.price_fetch_log (id bigint generated always as identity primary key, shop_id uuid not null references price_lab.shops(id) on delete cascade, at timestamptz not null default now(), mode text not null check (mode in ('cron','user')), gold_status text not null, fx_status text not null, fx_source text, note text);
create index on price_lab.price_fetch_log (shop_id, at desc);
alter table price_lab.shops enable row level security;
alter table price_lab.members enable row level security;
alter table price_lab.shop_settings enable row level security;
alter table price_lab.price_snapshots enable row level security;
alter table price_lab.price_fetch_log enable row level security;
insert into price_lab.shops (name_ar, customer_no) values ('محل تجريبي', 1);
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'prices_cron_secret', 'fetch-prices cron caller');
