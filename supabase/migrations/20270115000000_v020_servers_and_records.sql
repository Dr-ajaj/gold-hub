-- v020 (applied to the hub 2026-12-26): keep shop servers awake and say when one sleeps, plus «زبائن محتملين»,
-- «المصاريف» and «تذكيرات الخدمات».
--
-- Supabase pauses a free project after a week of low activity. The hub calls
-- every shop server each hour with its publishable key. A paused project
-- answers 540; it can only be resumed from the Supabase dashboard.

create table public.shop_pings (
  shop_id text primary key references public.shops(id) on delete cascade,
  status integer,          -- last HTTP answer, null = none
  last_ok timestamptz,     -- last time the server answered
  request_id bigint,       -- pg_net request still to be read
  alerted_on date
);
create table public.leads (
  id bigint generated always as identity primary key,
  name text not null check (length(trim(name)) > 0),
  phone text not null default '',
  note text not null default '',
  follow_on date,
  done boolean not null default false,
  created_at timestamptz not null default now()
);
create table public.expenses (
  id bigint generated always as identity primary key,
  title text not null check (length(trim(title)) > 0),
  amount numeric(12,2) not null check (amount > 0),
  currency text not null default 'USD',
  spent_on date not null default current_date,
  created_at timestamptz not null default now()
);
create table public.reminders (
  id bigint generated always as identity primary key,
  title text not null check (length(trim(title)) > 0),
  due_on date not null,
  done boolean not null default false,
  created_at timestamptz not null default now()
);

do $$
declare t text;
begin
  foreach t in array array['shop_pings', 'leads', 'expenses', 'reminders'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (private.is_developer())', t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (private.can_write())', t || '_ins', t);
    execute format('create policy %I on public.%I for update to authenticated using (private.can_write()) with check (private.can_write())', t || '_upd', t);
    execute format('create policy %I on public.%I for delete to authenticated using (private.can_write())', t || '_del', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

-- Reads last hour's answers, warns about silent servers, then calls again.
create or replace function private.ping_shops() returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0; req bigint;
begin
  update public.shop_pings p set
    status = a.status_code,
    last_ok = case when a.status_code between 200 and 299 then a.created else p.last_ok end,
    request_id = null
  from net._http_response a where a.id = p.request_id;

  for r in
    select s.id, s.name, p.status from public.shop_pings p
      join public.shops s on s.id = p.shop_id
     where (p.status = 540 or p.last_ok < now() - interval '2 days')
       and p.alerted_on is distinct from current_date
  loop
    perform net.http_post(
      url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
      body := jsonb_build_object('shop', r.id, 'title', 'سيرفر · ' || r.name,
        'text', case when r.status = 540 then 'دخل في الخمول، يحتاج إلى تشغيل'
                     else 'لا يرد منذ يومين، قريب من الخمول' end),
      timeout_milliseconds := 30000);
    update public.shop_pings set alerted_on = current_date where shop_id = r.id;
  end loop;

  for r in select id, server_url, server_public_key from public.shops
            where coalesce(server_url, '') <> '' and coalesce(server_public_key, '') <> ''
  loop
    select net.http_post(
      url := rtrim(r.server_url, '/') || '/rest/v1/rpc/screen_prices',
      headers := jsonb_build_object('Content-Type', 'application/json',
        'apikey', r.server_public_key),
      body := '{}'::jsonb,
      timeout_milliseconds := 30000) into req;
    insert into public.shop_pings (shop_id, request_id) values (r.id, req)
      on conflict (shop_id) do update set request_id = excluded.request_id;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function private.ping_shops() from public, anon, authenticated;

select cron.schedule('shops-keep-alive', '17 * * * *', $$select private.ping_shops();$$);
