-- gold-hub v0.0.2: «قفل إذا انشال وصول المطوّر» (decision 2026-12-09).
-- Every hour check-dev-access asks the Supabase Management API, with the
-- developer's own token (Edge secret DEV_SUPABASE_PAT, never stored here),
-- whether the developer can still reach each shop's Supabase project.
-- Two refusals in a row (403/404) lock the shop; one success unlocks it.
-- A bad/expired token (401) or a Supabase error never locks anyone.
-- Shop apps read only their own yes/no through public.shop_gate().

create table public.shop_access (
  shop_id text primary key references public.shops(id) on delete cascade,
  project_ref text not null check (project_ref ~ '^[a-z0-9]{20}$'),
  enabled boolean not null default true,
  status text not null default 'unknown',      -- ok | denied | token_error | error | unknown
  denials int not null default 0,              -- refusals in a row
  locked boolean not null default false,
  last_http int,
  last_checked_at timestamptz,
  last_ok_at timestamptz,
  locked_since timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.shop_access enable row level security;
create policy shop_access_dev_all on public.shop_access for all to authenticated
  using (private.is_developer()) with check (private.is_developer());

-- What a shop app sees: only "locked or not" for its own id.
create or replace function public.shop_gate(p_shop_id text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select jsonb_build_object('known', true, 'locked', a.enabled and a.locked,
                               'checked_at', a.last_checked_at)
       from public.shop_access a where a.shop_id = p_shop_id),
    jsonb_build_object('known', false, 'locked', false));
$$;
revoke all on function public.shop_gate(text) from public;
grant execute on function public.shop_gate(text) to anon, authenticated;

-- First shop.
insert into public.shops (id, name, country, server_url)
values ('dar_dahab', 'دار دهب', 'SY', 'https://llzpjbbgmauobyykajtg.supabase.co')
on conflict (id) do nothing;
insert into public.shop_access (shop_id, project_ref)
values ('dar_dahab', 'llzpjbbgmauobyykajtg') on conflict (shop_id) do nothing;

-- Cron secret: generated inside the database, never leaves it.
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'access_cron_secret')
where not exists (select 1 from vault.secrets where name = 'access_cron_secret');
