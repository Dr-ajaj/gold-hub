-- v019 «رسائل الدعم»: closing a conversation deletes it on the shop's server;
-- the hub keeps one line of it (shop, day, an optional title). Safe to run twice.
create table if not exists public.support_closed (
  id uuid primary key default gen_random_uuid(),
  shop_name text not null check (length(shop_name) between 1 and 200),
  title text not null default '' check (length(title) <= 200),
  closed_at timestamptz not null default now()
);
alter table public.support_closed enable row level security;
revoke all on public.support_closed from anon, authenticated;
grant select, insert on public.support_closed to authenticated;
drop policy if exists support_closed_read on public.support_closed;
create policy support_closed_read on public.support_closed for select to authenticated using (private.is_developer());
drop policy if exists support_closed_add on public.support_closed;
create policy support_closed_add on public.support_closed for insert to authenticated with check (private.can_write());
notify pgrst, 'reload schema';
