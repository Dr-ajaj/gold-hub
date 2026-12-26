-- v016: «ملخص الصبح», one push to the developer every morning with what needs
-- him today: payments late or due, contracts ending, errors of the last day
-- and shops with no backup for more than two days. Nothing to say = no push.

create or replace function private.morning_summary(p_today date) returns text
language sql stable security definer set search_path = '' as $$
  with n as (
    select
      (select count(*) from public.billing where next_due < p_today) as late,
      (select count(*) from public.billing where next_due = p_today) as due,
      (select count(*) from public.contracts
        where ends_on between p_today and p_today + 7) as contracts,
      (select count(*) from public.crash_reports
        where resolved_at is null and last_at > p_today - 1) as crashes,
      (select count(*) from public.shops s where not exists (
        select 1 from public.shop_backups b
         where b.shop_id = s.id and b.taken_at > p_today - 2)) as stale
  )
  select nullif(concat_ws(' · ',
    case when late > 0 then 'دفعات متأخرة: ' || late end,
    case when due > 0 then 'دفعات اليوم: ' || due end,
    case when contracts > 0 then 'عقود تنتهي خلال أسبوع: ' || contracts end,
    case when crashes > 0 then 'أعطال: ' || crashes end,
    case when stale > 0 then 'محلات بلا نسخة حديثة: ' || stale end), '')
  from n;
$$;

create or replace function private.send_morning_summary() returns integer
language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  t := private.morning_summary((now() at time zone 'Asia/Damascus')::date);
  if t is null then return 0; end if;
  perform net.http_post(
    url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
    body := jsonb_build_object('title', 'ملخص الصباح', 'text', t),
    timeout_milliseconds := 30000);
  return 1;
end $$;
revoke execute on function private.morning_summary(date), private.send_morning_summary()
  from public, anon, authenticated;

-- 08:00 in Damascus and Riyadh, every day.
select cron.schedule('morning-summary-daily', '0 5 * * *',
  $$select private.send_morning_summary();$$);
