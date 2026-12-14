-- NOTE (2026-12-14): this file was applied to the live hub server outside the migration history
-- (its tables and columns exist live, but schema_migrations has no row for it). Kept here as the record.
-- v004: the rest of the hub tools (hub server only, nothing on the shops' servers).
-- Support staff (read only), read-only mode, pilot shops, maintenance,
-- settings backups, changelog, contracts, exchange rates.

-- ---------- roles + read-only mode ----------
alter table public.developers
  add column if not exists role text not null default 'admin'
    check (role in ('admin', 'support')),
  add column if not exists name text;

create table if not exists public.hub_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);
insert into public.hub_settings (key, value) values ('read_only', 'false'::jsonb)
  on conflict (key) do nothing;
alter table public.hub_settings enable row level security;

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.developers d
    join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and u.email_confirmed_at is not null and d.role = 'admin'
  );
$$;

-- Writes: an admin, and read-only mode off.
create or replace function private.can_write() returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_admin() and not coalesce(
    (select (value #>> '{}')::boolean from public.hub_settings where key = 'read_only'), false);
$$;
revoke all on function private.is_admin(), private.can_write() from public;
grant execute on function private.is_admin(), private.can_write() to authenticated;

create policy hub_settings_read on public.hub_settings for select to authenticated
  using (private.is_developer());
-- Only an admin switches read-only mode (also while it is on).
create policy hub_settings_admin on public.hub_settings for all to authenticated
  using (private.is_admin()) with check (private.is_admin());

-- Admin manages the team list; everyone on it can read it.
create policy developers_admin on public.developers for all to authenticated
  using (private.is_admin()) with check (private.is_admin());

-- ---------- new columns on shops ----------
alter table public.shops
  add column if not exists city text,
  add column if not exists pilot boolean not null default false,
  add column if not exists maintenance boolean not null default false;

-- ---------- new tables ----------
create table if not exists public.shop_backups (
  id bigint generated always as identity primary key,
  shop_id text not null references public.shops(id) on delete cascade,
  taken_at timestamptz not null default now(),
  data jsonb not null
);
create index if not exists shop_backups_shop_idx on public.shop_backups (shop_id, taken_at desc);

create table if not exists public.changelog (
  id bigint generated always as identity primary key,
  app text not null,                    -- e.g. dar_dahab, hub
  version text not null,                -- dotted, e.g. 1.3.12
  released_on date not null default current_date,
  notes text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.contracts (
  shop_id text primary key references public.shops(id) on delete cascade,
  starts_on date,
  ends_on date,
  terms text not null default '',
  remind_days int not null default 30 check (remind_days between 1 and 365),
  updated_at timestamptz not null default now()
);

create table if not exists public.fx_rates (
  currency text primary key check (currency ~ '^[A-Z]{3}$'),
  usd_per_unit numeric(18,8) not null check (usd_per_unit > 0),
  updated_at timestamptz not null default now()
);
insert into public.fx_rates (currency, usd_per_unit) values ('USD', 1)
  on conflict (currency) do nothing;

alter table public.shop_backups enable row level security;
alter table public.changelog enable row level security;
alter table public.contracts enable row level security;
alter table public.fx_rates enable row level security;

-- ---------- policies: read = team, write = admin + not read-only ----------
do $$
declare t text;
begin
  foreach t in array array['shops','shop_access','payments','billing','shop_notes',
                           'message_templates','shop_backups','changelog','contracts','fx_rates']
  loop
    execute format('drop policy if exists %I on public.%I', t || '_dev_all', t);
    execute format('drop policy if exists %I on public.%I', 'templates_dev_all', t);
    execute format('create policy %I on public.%I for select to authenticated using (private.is_developer())',
                   t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (private.can_write())',
                   t || '_ins', t);
    execute format('create policy %I on public.%I for update to authenticated using (private.can_write()) with check (private.can_write())',
                   t || '_upd', t);
    execute format('create policy %I on public.%I for delete to authenticated using (private.can_write())',
                   t || '_del', t);
  end loop;
end $$;

-- The app asks who it is and whether read-only mode is on.
create or replace function public.hub_whoami() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'developer', private.is_developer(),
    'admin', private.is_admin(),
    'read_only', not private.can_write());
$$;
revoke all on function public.hub_whoami() from public, anon;
grant execute on function public.hub_whoami() to authenticated;
