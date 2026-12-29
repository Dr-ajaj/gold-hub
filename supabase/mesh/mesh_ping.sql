-- شبكة النداء الآلي (mesh ping) — كل سيرفر ينادي باقي السيرفرات كل 3 ساعات،
-- حتى لو خمل سيرفر أو وقفت مهمته، يبقى الباقون نشطين ويُبقونه نشطاً.
-- الرد 540 يعني أن السيرفر دخل في الخمول (يُشغَّل من لوحة Supabase فقط).
--
-- Heartbeat mesh: every server calls every other server every 3 hours, so
-- Supabase's 7-day idle pause never hits any of them even if one server's own
-- job stops. Answer 540 = target is paused (resume it from the dashboard).
--
-- Adds new objects only (nothing existing is changed):
--   public.mesh_peers   one row per peer (url, publishable key, last call/status/last_ok); RLS on, no grants
--   public.mesh_ping()  tiny read-only RPC the peers call (anon)
--   private.mesh_run()  reads last run's answers from net._http_response, then calls each peer
--   public.mesh_status() read-only view of the peers for the developer (no keys)
--   cron job 'mesh-ping' every 3 hours, staggered per server
-- Needs pg_net and pg_cron (already on every gold server). Does not touch
-- server_version(). pg_net keeps answers ~6 h, so a 3-hour cycle reads them in time.
--
-- Placeholders: <MINUTE> <HOURS> per server (hub '37 */3', gold-saudi '27 1-23/3',
-- Dar Dahab '47 2-23/3'); peer rows are inserted separately (keys never committed).
-- A peer without mesh_ping yet can be called on another read-only RPC
-- (e.g. rpc = 'screen_prices', which the hub already calls hourly).

create table public.mesh_peers (
  name       text primary key,
  url        text not null,
  key        text not null,               -- the peer's publishable (anon) key
  rpc        text not null default 'mesh_ping',
  request_id bigint,                      -- pg_net request of the last call
  last_call  timestamptz,
  status     integer,                     -- last HTTP answer; 0 = no answer / timeout; 540 = paused
  last_ok    timestamptz                  -- last 2xx answer
);
alter table public.mesh_peers enable row level security;
revoke all on public.mesh_peers from public, anon, authenticated;

create function public.mesh_ping() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('at', now(), 'peers', (select count(*) from public.mesh_peers));
$$;
revoke all on function public.mesh_ping() from public;
grant execute on function public.mesh_ping() to anon, authenticated;

create function private.mesh_run() returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0; req bigint;
begin
  update public.mesh_peers p set
    status = coalesce(a.status_code, 0),
    last_ok = case when a.status_code between 200 and 299 then a.created else p.last_ok end,
    request_id = null
  from net._http_response a where a.id = p.request_id;

  for r in select name, url, key, rpc from public.mesh_peers loop
    select net.http_post(
      url := rtrim(r.url, '/') || '/rest/v1/rpc/' || r.rpc,
      headers := jsonb_build_object('Content-Type', 'application/json', 'apikey', r.key),
      body := '{}'::jsonb,
      timeout_milliseconds := 30000) into req;
    update public.mesh_peers set request_id = req, last_call = now() where name = r.name;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function private.mesh_run() from public, anon, authenticated;

create function public.mesh_status()
returns table (peer text, status integer, last_ok timestamptz, last_call timestamptz, paused boolean)
language sql stable security definer set search_path = '' as $$
  select name, status, last_ok, last_call, status = 540
    from public.mesh_peers
   where private.is_developer()   -- drop this line on a server without private.is_developer()
   order by name;
$$;
revoke all on function public.mesh_status() from public, anon;
grant execute on function public.mesh_status() to authenticated;

select cron.schedule('mesh-ping', '<MINUTE> <HOURS> * * *', $$select private.mesh_run();$$);

-- Peers (run separately, per server, never commit keys):
-- insert into public.mesh_peers (name, url, key, rpc) values
--   ('<peer name>', 'https://<ref>.supabase.co', '<peer publishable key>', 'mesh_ping');
