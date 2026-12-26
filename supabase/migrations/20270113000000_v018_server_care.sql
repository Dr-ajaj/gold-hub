-- v018 «صحة السيرفرات»: the hub's own size, and clearing its housekeeping
-- records on demand. Shops, contracts, licences and backups are never touched.
create or replace function private.hub_server_status() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_developer() then raise exception 'developer only' using errcode = '42501'; end if;
  return jsonb_build_object('db_bytes', pg_database_size(current_database()), 'limit_bytes', 524288000);
end $$;

-- p_what: any of 'crashes' (solved ones), 'push', 'jobs'.
create or replace function private.hub_server_clean(p_what text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare k int; v_total int := 0;
begin
  if not private.can_write() then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_what is null or not p_what <@ array['crashes','push','jobs'] then
    raise exception 'bad request' using errcode = '22023';
  end if;
  if 'crashes' = any(p_what) then
    delete from public.crash_reports where resolved_at is not null; get diagnostics k = row_count; v_total := v_total + k;
  end if;
  if 'push' = any(p_what) then
    delete from public.push_log where true; get diagnostics k = row_count; v_total := v_total + k;
  end if;
  if 'jobs' = any(p_what) and to_regclass('cron.job_run_details') is not null then
    execute 'delete from cron.job_run_details where end_time is not null'; get diagnostics k = row_count; v_total := v_total + k;
  end if;
  return jsonb_build_object('total', v_total);
end $$;

create or replace function public.hub_server_status() returns jsonb
language sql security invoker set search_path = '' as $$ select private.hub_server_status(); $$;
create or replace function public.hub_server_clean(p_what text[]) returns jsonb
language sql security invoker set search_path = '' as $$ select private.hub_server_clean(p_what); $$;
revoke execute on function private.hub_server_status(), private.hub_server_clean(text[]),
  public.hub_server_status(), public.hub_server_clean(text[]) from public, anon;
grant execute on function private.hub_server_status(), private.hub_server_clean(text[]),
  public.hub_server_status(), public.hub_server_clean(text[]) to authenticated;
