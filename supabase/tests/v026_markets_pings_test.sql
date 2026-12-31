-- Local test of v026 on plain Postgres 16 (see run.sh). Everything rolls back.
\set ON_ERROR_STOP 1
begin;
delete from public.shops;
insert into public.shops(id, name, country) values ('a', 'محل أ', 'SA'), ('b', 'محل ب', 'SY');
do $$
declare n int; t timestamptz := now() - interval '3 minutes';
begin
  -- packages: the old ones are Saudi; only the two markets are taken.
  assert not exists (select 1 from public.plans where market <> 'SA') and exists (select 1 from public.plans), 'old packages are Saudi';
  insert into public.plans (name, market, currency) values ('سورية', 'SY', 'USD');
  insert into public.plans (name) values ('كما كانت');
  assert (select market || currency from public.plans where name = 'كما كانت') = 'SASAR', 'defaults';
  begin insert into public.plans (name, market) values ('x', 'XX'); assert false, 'bad market';
  exception when check_violation then null; end;

  -- pings: the answer is read once, a failed one keeps the last good time.
  insert into public.shop_pings (shop_id, last_ok, request_id) values ('a', now() - interval '2 hours', 901), ('b', t - interval '1 day', 902);
  insert into net._http_response (id, status_code, created) values (901, 200, t), (902, 540, t);
  n := private.collect_pings();
  assert n = 2, 'two answers';
  assert (select status = 200 and last_ok = t and request_id is null from public.shop_pings where shop_id = 'a'), 'a answered';
  assert (select status = 540 and last_ok = t - interval '1 day' from public.shop_pings where shop_id = 'b'), 'b asleep, old time stays';
  assert private.collect_pings() = 0, 'nothing twice';
  assert private.ping_shops() = 0, 'the hourly call still runs';

  -- reminders: due once, not before their time, not when read or deleted.
  delete from public.hub_settings where key like 'alerts%';
  assert private.alert_reminders() = 0, 'no alerts saved yet';
  update public.hub_settings set value = to_jsonb(now() - interval '6 minutes') where key = 'alerts_rung';
  insert into public.hub_settings (key, value) values ('alerts', jsonb_build_object('items', jsonb_build_object(
    'due',   jsonb_build_object('shop', 'أ', 'title', 'ت', 'state', 'later', 'until', to_char((now() - interval '2 minutes') at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')),
    'later', jsonb_build_object('shop', 'أ', 'title', 'ت', 'state', 'later', 'until', to_char((now() + interval '1 hour') at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')),
    'gone',  jsonb_build_object('shop', 'أ', 'title', 'ت', 'state', 'deleted', 'until', to_char((now() - interval '2 minutes') at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')),
    'odd',   jsonb_build_object('state', 'later', 'until', 'soon'))));
  assert private.alert_reminders() = 1, 'one is due';
  assert private.alert_reminders() = 0, 'rings once';
  update public.hub_settings set value = '"x"' where key = 'alerts';
  assert private.alert_reminders() = 0, 'odd value';

  assert not has_function_privilege('authenticated', 'private.collect_pings()', 'execute'), 'closed';
  assert not has_function_privilege('authenticated', 'private.alert_reminders()', 'execute'), 'closed';
  assert (select count(distinct name) from cron.job where name in ('shops-ping-collect', 'alert-reminders')) = 2, 'cron';
end $$;
rollback;
select 'v026 test ok';
