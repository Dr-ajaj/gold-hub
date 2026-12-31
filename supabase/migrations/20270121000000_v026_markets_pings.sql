-- v026: packages per market, ping answers read right away, alert reminders.
-- Hub only. Adds one column, two functions and two cron jobs; no row is
-- changed or deleted. Safe to run twice. Paste it whole in the SQL Editor.

-- ---------- 1. packages of each market ----------
-- Every package there now is a Saudi one. Who reads and writes public.plans
-- stays as in v023 (the policies are on the rows, not on the columns).
alter table public.plans add column if not exists market text not null default 'SA';
alter table public.plans drop constraint if exists plans_market_known;
alter table public.plans add constraint plans_market_known check (market in ('SA', 'SY'));

-- ---------- 2. the answer of each hourly call ----------
-- shops-keep-alive calls the shops' servers at :17 but read the answers only
-- on its next run, so «آخر رد» was an hour behind. This reads them at :19.
create or replace function private.collect_pings() returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  update public.shop_pings p set
    status = a.status_code,
    last_ok = case when a.status_code between 200 and 299 then a.created else p.last_ok end,
    request_id = null
  from net._http_response a where a.id = p.request_id;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function private.collect_pings() from public, anon, authenticated;
select cron.schedule('shops-ping-collect', '19 * * * *', $$select private.collect_pings();$$);

-- ---------- 3. «ذكّرني لاحقاً» rings the phone ----------
-- The hub app keeps the state of the alerts in hub_settings ('alerts'):
-- {"items": {<id>: {"shop", "title", "detail", "state", "until", ...}}}.
-- Every 5 minutes: whatever was put off until a time that has just come.
create or replace function private.alert_reminders() returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0; v_items jsonb; v_from timestamptz; v_now timestamptz := now();
begin
  select value -> 'items' into v_items from public.hub_settings where key = 'alerts';
  select (value #>> '{}')::timestamptz into v_from from public.hub_settings where key = 'alerts_rung';
  insert into public.hub_settings (key, value, updated_at) values ('alerts_rung', to_jsonb(v_now), v_now)
    on conflict (key) do update set value = excluded.value, updated_at = excluded.updated_at;
  if v_items is null or jsonb_typeof(v_items) <> 'object' then return 0; end if;
  v_from := greatest(coalesce(v_from, v_now - interval '5 minutes'), v_now - interval '1 day');
  for r in
    select e.value ->> 'shop' as shop, e.value ->> 'title' as title, e.value ->> 'detail' as detail
      from jsonb_each(v_items) e
     where e.value ->> 'state' = 'later'
       and case when e.value ->> 'until' ~ '^\d{4}-\d\d-\d\dT\d\d:\d\d' then (e.value ->> 'until')::timestamptz end
           between v_from + interval '1 microsecond' and v_now
     limit 20
  loop
    perform net.http_post(
      url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
      body := jsonb_build_object('title', 'تذكير · ' || coalesce(r.shop, ''), 'text', concat_ws(' · ', r.title, r.detail)),
      timeout_milliseconds := 30000);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function private.alert_reminders() from public, anon, authenticated;
select cron.schedule('alert-reminders', '*/5 * * * *', $$select private.alert_reminders();$$);

notify pgrst, 'reload schema';
select 'v026 ok' as done;
