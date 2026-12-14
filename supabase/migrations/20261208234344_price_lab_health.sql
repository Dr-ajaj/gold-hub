-- Applied live on 2026-12-08 (copied exactly from the live migration history).
-- LAB copy (no developer check: price_lab is not reachable through the API).
create or replace function price_lab.price_health()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((select jsonb_agg(x order by x.shop_name) from (
    select s.id as shop_id, s.name_ar as shop_name,
      h.last_run_at, h.last_gold_status, h.last_fx_status, h.last_ok_gold_at, h.last_ok_fx_at,
      (h.last_run_at is not null and (
          h.last_run_at < now() - interval '1 hour'
       or coalesce(h.last_ok_gold_at, h.first_run_at) < now() - interval '1 hour'
       or coalesce(h.last_ok_fx_at, h.first_run_at) < now() - interval '1 hour')) as alert
    from price_lab.shops s
    left join lateral (
      select max(l.at) as last_run_at, min(l.at) as first_run_at,
        max(l.at) filter (where l.gold_status = 'ok') as last_ok_gold_at,
        max(l.at) filter (where l.fx_status = 'ok') as last_ok_fx_at,
        (array_agg(l.gold_status order by l.at desc) filter (where l.gold_status <> 'cached'))[1] as last_gold_status,
        (array_agg(l.fx_status order by l.at desc) filter (where l.fx_status <> 'cached'))[1] as last_fx_status
      from price_lab.price_fetch_log l where l.shop_id = s.id
    ) h on true
  ) x), '[]'::jsonb);
$$;
revoke execute on function price_lab.price_health() from public, anon, authenticated;
