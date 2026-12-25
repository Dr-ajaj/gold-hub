-- v013: old records of the hub's own housekeeping leave by themselves, daily.
-- Crash reports: solved ones 30 days after they were last seen, any other 180
-- days after. (One that comes back is reported again as new.) Push counters
-- (no message text) after 90 days. Shops, licences and backups: never touched.
create or replace function private.cleanup_old() returns int
language plpgsql security definer set search_path = '' as $$
declare n1 int; n2 int;
begin
  delete from public.crash_reports
    where last_at < now() - case when resolved_at is not null then interval '30 days' else interval '180 days' end;
  get diagnostics n1 = row_count;
  delete from public.push_log where at < now() - interval '90 days';
  get diagnostics n2 = row_count;
  return n1 + n2;
end $$;
revoke all on function private.cleanup_old() from public, anon, authenticated;
create extension if not exists pg_cron;
select cron.schedule('cleanup-old-daily', '23 3 * * *', $$select private.cleanup_old()$$);
