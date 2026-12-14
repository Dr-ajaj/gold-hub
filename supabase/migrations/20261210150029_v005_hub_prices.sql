-- v005: «أسعار الدهب» — read the hub's own 15-minute price fetch (schema
-- price_lab, filled by the fetch-prices Edge Function on gold-hub). Read only,
-- developer/support only. Nothing on the shops' servers.
create or replace function public.hub_prices(p_hours int default 48) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_developer() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'gold', (select to_jsonb(s) from (select taken_at, gold from price_lab.price_snapshots
              where source = 'sp_today' and gold <> '{}'::jsonb order by taken_at desc limit 1) s),
    'fx', (select to_jsonb(s) from (select taken_at, usd_buy, usd_sell from price_lab.price_snapshots
              where usd_sell is not null order by taken_at desc limit 1) s),
    'history', coalesce((select jsonb_agg(jsonb_build_object('at', taken_at, 'g21', (gold #>> '{21,usd_sell}')::numeric) order by taken_at)
              from price_lab.price_snapshots
              where source = 'sp_today' and gold ? '21'
                and taken_at > now() - make_interval(hours => least(greatest(coalesce(p_hours, 48), 1), 24 * 31))), '[]'::jsonb),
    'last_run', (select to_jsonb(l) from (select at, gold_status, fx_status from price_lab.price_fetch_log order by at desc limit 1) l));
end $$;
revoke all on function public.hub_prices(int) from public, anon;
grant execute on function public.hub_prices(int) to authenticated;
