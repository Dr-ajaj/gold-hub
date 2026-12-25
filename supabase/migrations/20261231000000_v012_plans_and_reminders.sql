-- v012 (2026-12-25): subscription packages, each shop's package and data,
-- and the daily push reminder before a subscription ends.
-- Hub only and additive: no shop server is touched, no existing row changes.

-- ---------- packages ----------
-- limits: {branches,users,pieces,groups,karats,workshops}; missing = no limit.
-- features: keys of the hub app's feature list (lib/src/plans.dart).
create table public.plans (
  id text primary key default gen_random_uuid()::text,
  name text not null check (length(trim(name)) between 1 and 60),
  description text not null default '' check (length(description) <= 1000),
  currency text not null default 'SAR' check (length(currency) between 2 and 6),
  month_base numeric(12,2) check (month_base >= 0),
  month_price numeric(12,2) check (month_price >= 0),
  life_base numeric(12,2) check (life_base >= 0),
  life_price numeric(12,2) check (life_price >= 0),
  limits jsonb not null default '{}'::jsonb check (jsonb_typeof(limits) = 'object'),
  features text[] not null default '{}',
  sort integer not null default 100,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One row per shop that has a package. custom = its own prices, limits and
-- features (started from plan_id); else everything comes from the package.
create table public.shop_plans (
  shop_id text primary key references public.shops(id) on delete cascade,
  plan_id text not null references public.plans(id) on delete restrict,
  custom boolean not null default false,
  month_price numeric(12,2) check (month_price >= 0),
  life_price numeric(12,2) check (life_price >= 0),
  limits jsonb check (limits is null or jsonb_typeof(limits) = 'object'),
  features text[],
  updated_at timestamptz not null default now()
);
create index shop_plans_plan_idx on public.shop_plans (plan_id);

-- What the shop shows to customers later, and its papers. The owner's name
-- and phone stay in billing (v010), the shop's name and city in shops.
create table public.shop_profiles (
  shop_id text primary key references public.shops(id) on delete cascade,
  email text check (length(email) <= 160),
  cr_number text check (length(cr_number) <= 40),
  vat_number text check (length(vat_number) <= 40),
  hours text check (length(hours) <= 160),
  address text check (length(address) <= 300),
  description text check (length(description) <= 1000),
  map_url text check (map_url ~ '^https://' and length(map_url) <= 600),
  updated_at timestamptz not null default now()
);

alter table public.plans enable row level security;
alter table public.shop_plans enable row level security;
alter table public.shop_profiles enable row level security;
create policy plans_dev_all on public.plans for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
create policy shop_plans_dev_all on public.shop_plans for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
create policy shop_profiles_dev_all on public.shop_profiles for all to authenticated
  using (private.is_developer()) with check (private.is_developer());
grant select, insert, update, delete on public.plans, public.shop_plans, public.shop_profiles to authenticated;

-- The four packages of the fees file (Saudi market).
insert into public.plans (id, name, description, month_base, month_price, life_base, life_price, limits, features, sort)
values
  ('basic', 'الأساسية', 'الحسبة الكاملة والفواتير والعملاء', 199, 149, 8900, 7120,
   '{"branches":1,"users":2,"pieces":1000,"groups":5,"karats":2,"workshops":5}',
   '{calc,drafts,zakat,qr,reports,customers,whatsapp,zatca,permissions,support}', 1),
  ('pro', 'الاحترافية', 'تضيف المخزون بالقطعة والصندوق اليومي', 299, 249, 12900, 10320,
   '{"branches":3,"users":6,"pieces":2000,"groups":10,"karats":5,"workshops":12}',
   '{calc,drafts,zakat,qr,reports,customers,whatsapp,zatca,permissions,support,stock,stickers,scrap,cashbox,compare,settings_tools}', 2),
  ('complete', 'الشاملة', 'تضيف الفروع ولوحة المالك والمصروفات', 399, 349, 18900, 15120,
   '{"branches":5,"users":12,"pieces":5000,"groups":20,"workshops":20}',
   '{calc,drafts,zakat,qr,reports,customers,whatsapp,zatca,permissions,support,stock,stickers,scrap,cashbox,compare,settings_tools,expenses,transfer,owner_panel,priority_support}', 3),
  ('diamond', 'الماسية', 'كل المزايا مع ثماني مزايا حصرية', 499, 449, 21900, 17520,
   '{"branches":10,"users":25,"pieces":10000,"groups":50,"workshops":40}',
   '{calc,drafts,zakat,qr,reports,customers,whatsapp,zatca,permissions,support,stock,stickers,scrap,cashbox,compare,settings_tools,expenses,transfer,owner_panel,priority_support,shield,showcase,album,vip,expert_eye,seasons,opportunity,wealth}', 4);

-- ---------- reminders ----------
-- License end of each shop, copied here by the hub app whenever it reads the
-- shop (the hub server itself never signs in to a shop). null = permanent.
alter table public.shops add column if not exists license_until date;

create or replace function private.days_left_ar(d integer) returns text
language sql immutable set search_path = '' as $$
  select case
    when d < -10 then 'انتهى منذ ' || -d || ' يوماً'
    when d < -2 then 'انتهى منذ ' || -d || ' أيام'
    when d = -2 then 'انتهى منذ يومين'
    when d = -1 then 'انتهى أمس'
    when d = 0 then 'ينتهي اليوم'
    when d = 1 then 'باقي يوم واحد'
    when d = 2 then 'باقي يومان'
    when d <= 10 then 'باقي ' || d || ' أيام'
    else 'باقي ' || d || ' يوماً' end;
$$;

-- What to say on a day: the nearer of the next payment and the license end,
-- 7, 3, 2, 1 and 0 days before, then 1, 3 and 7 days after. One line a shop.
create or replace function private.subscription_reminders(p_today date)
returns table (shop_id text, title text, body text)
language sql stable security definer set search_path = '' as $$
  select s.id,
    case when b.kind = 'monthly' then 'الاشتراك الشهري · ' else 'الاشتراك · ' end || s.name,
    private.days_left_ar(x.due - p_today)
  from public.shops s
  left join public.billing b on b.shop_id = s.id
  cross join lateral (select least(b.next_due, s.license_until) as due) x
  where x.due - p_today in (7, 3, 2, 1, 0, -1, -3, -7);
$$;

create or replace function private.send_subscription_reminders() returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0;
begin
  for r in select * from private.subscription_reminders((now() at time zone 'Asia/Riyadh')::date) loop
    perform net.http_post(
      url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
      body := jsonb_build_object('shop', r.shop_id, 'title', r.title, 'text', r.body),
      timeout_milliseconds := 30000);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function private.days_left_ar(integer), private.subscription_reminders(date),
  private.send_subscription_reminders() from public, anon, authenticated;

-- 10:00 in Riyadh, every day.
select cron.schedule('subscription-reminders-daily', '0 7 * * *',
  $$select private.send_subscription_reminders();$$);
