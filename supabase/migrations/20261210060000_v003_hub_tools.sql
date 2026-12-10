-- v003: hub-only tools (nothing on the shops' servers).
-- Payments + reminders, notes per shop, message templates. Developer only.

create table public.payments (
  id bigint generated always as identity primary key,
  shop_id text not null references public.shops(id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  currency text not null default 'USD',
  paid_on date not null default current_date,
  period_note text,
  created_at timestamptz not null default now()
);
create index payments_shop_idx on public.payments (shop_id, paid_on desc);

-- Next due date + usual amount per shop (one row per shop).
create table public.billing (
  shop_id text primary key references public.shops(id) on delete cascade,
  next_due date,
  amount numeric(12,2),
  currency text not null default 'USD',
  updated_at timestamptz not null default now()
);

create table public.shop_notes (
  id bigint generated always as identity primary key,
  shop_id text not null references public.shops(id) on delete cascade,
  body text not null check (length(trim(body)) > 0),
  created_at timestamptz not null default now()
);
create index shop_notes_shop_idx on public.shop_notes (shop_id, created_at desc);

create table public.message_templates (
  id bigint generated always as identity primary key,
  title text not null,
  body text not null,
  created_at timestamptz not null default now()
);

alter table public.payments enable row level security;
alter table public.billing enable row level security;
alter table public.shop_notes enable row level security;
alter table public.message_templates enable row level security;
create policy payments_dev_all on public.payments for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
create policy billing_dev_all on public.billing for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
create policy shop_notes_dev_all on public.shop_notes for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
create policy templates_dev_all on public.message_templates for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
