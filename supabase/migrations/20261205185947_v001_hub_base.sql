-- gold-hub v0.0.1: base of «قاعدة البيانات» (developer hub).
-- Control data only (shops registry, my audit log). Sales data stays on each shop's server.
-- Only e-mails in public.developers (with a confirmed e-mail) can read or write anything.

create schema if not exists private;

create table public.developers (
  email text primary key check (email = lower(email)),
  created_at timestamptz not null default now()
);
alter table public.developers enable row level security;
insert into public.developers (email) values ('dr.mohammedajaj@gmail.com');

create or replace function private.is_developer() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.developers d
    join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and u.email_confirmed_at is not null
  );
$$;
revoke all on function private.is_developer() from public;
grant usage on schema private to authenticated;
grant execute on function private.is_developer() to authenticated;

create policy developers_self on public.developers for select to authenticated
  using (private.is_developer());

-- Registry of shop apps connected to the hub.
create table public.shops (
  id text primary key,                       -- e.g. dar_dahab
  name text not null,
  country text not null,                     -- SY, SA ...
  server_url text,                           -- shop's own Supabase URL
  server_public_key text,                    -- shop's publishable (anon) key, never a secret key
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.shops enable row level security;
create policy shops_dev_all on public.shops for all to authenticated
  using (private.is_developer()) with check (private.is_developer());

-- Everything I do in the hub (who, what, when).
create table public.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor_email text not null default lower(coalesce(auth.jwt() ->> 'email', '')),
  action text not null,
  shop_id text references public.shops(id) on delete set null,
  detail jsonb not null default '{}'::jsonb
);
alter table public.audit_log enable row level security;
create policy audit_dev_read on public.audit_log for select to authenticated using (private.is_developer());
create policy audit_dev_insert on public.audit_log for insert to authenticated with check (private.is_developer());

-- Lets the app ask "am I the developer?" right after sign-in.
create or replace function public.hub_whoami() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('developer', private.is_developer());
$$;
revoke all on function public.hub_whoami() from public, anon;
grant execute on function public.hub_whoami() to authenticated;
