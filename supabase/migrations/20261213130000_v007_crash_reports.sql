-- gold-hub v007 (2026-12-13): «تقارير الأعطال» (REFERENCE §24).
-- Shop apps send cleaned error reports (no sales/customers/numbers, §15)
-- through public.report_crashes() with the public key, like shop_gate().
-- One row per (shop, kind) with a counter. A NEW kind pushes to the
-- developer's phone (decision 2026-12-13), at most once per shop per 10 min.

create table if not exists public.crash_reports (
  id bigint generated always as identity primary key,
  shop_id text not null references public.shops(id) on delete cascade,
  fingerprint text not null check (fingerprint ~ '^[0-9a-f]{8}$'),
  kind text not null,
  message text not null default '',
  stack text not null default '',
  platform text not null default '',
  app_version text not null default '',
  app_build int not null default 0,
  count int not null default 1,
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now(),
  resolved_at timestamptz,
  unique (shop_id, fingerprint)
);
alter table public.crash_reports enable row level security;
create policy crash_reports_dev on public.crash_reports for all to authenticated
  using (private.is_developer()) with check (private.is_developer());

-- Takes up to 50 kinds per call. Returns how many were taken.
create or replace function public.report_crashes(p_shop_id text, p_reports jsonb)
returns int language plpgsql security definer set search_path = '' as $$
declare
  r jsonb;
  n int := 0;
  new_kinds int := 0;
  first_kind text;
  shop_name text;
  was_new boolean;
begin
  select s.name into shop_name from public.shops s where s.id = p_shop_id;
  if shop_name is null or jsonb_typeof(p_reports) <> 'array' then return 0; end if;
  for r in select * from jsonb_array_elements(p_reports) limit 50 loop
    continue when coalesce(r->>'fingerprint', '') !~ '^[0-9a-f]{8}$';
    -- Cap per shop so a flood can't fill the hub.
    if not exists (select 1 from public.crash_reports c
                   where c.shop_id = p_shop_id and c.fingerprint = r->>'fingerprint')
       and (select count(*) from public.crash_reports c where c.shop_id = p_shop_id) >= 500 then
      continue;
    end if;
    insert into public.crash_reports as c
      (shop_id, fingerprint, kind, message, stack, platform, app_version, app_build, count, first_at, last_at)
    values (
      p_shop_id, r->>'fingerprint',
      left(coalesce(r->>'kind', ''), 120),
      left(coalesce(r->>'message', ''), 400),
      left(coalesce(r->>'stack', ''), 2000),
      left(coalesce(r->>'platform', ''), 20),
      left(coalesce(r->>'app_version', ''), 20),
      least(greatest(coalesce((r->>'app_build')::numeric, 0), 0), 1000000)::int,
      least(greatest(coalesce((r->>'count')::numeric, 1), 1), 100000)::int,
      now(), now())
    on conflict (shop_id, fingerprint) do update set
      count = least(c.count + excluded.count, 100000000),
      last_at = now(),
      app_version = excluded.app_version,
      app_build = excluded.app_build,
      platform = excluded.platform,
      resolved_at = null            -- came back after «انحلّت»: open again
    returning (xmax = 0) into was_new;
    n := n + 1;
    if was_new then
      new_kinds := new_kinds + 1;
      first_kind := coalesce(first_kind, left(coalesce(r->>'kind', ''), 120));
    end if;
  end loop;

  if new_kinds > 0 and not exists (
    select 1 from public.push_log l
    where l.shop_id = p_shop_id and l.direction = 'crash' and l.at > now() - interval '10 minutes') then
    insert into public.push_log (shop_id, direction) values (p_shop_id, 'crash');
    perform net.http_post(
      url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
      body := jsonb_build_object(
        'kind', 'crash', 'shop', p_shop_id,
        'title', 'عطل جديد · ' || shop_name,
        'text', case when new_kinds = 1 then first_kind
                     else first_kind || ' + ' || (new_kinds - 1) || ' غيرو' end),
      timeout_milliseconds := 20000);
  end if;
  return n;
end $$;
revoke all on function public.report_crashes(text, jsonb) from public;
grant execute on function public.report_crashes(text, jsonb) to anon, authenticated;
