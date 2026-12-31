-- v025 «طلب التجربة»: the public trial page adds a row to «زبائن محتملين».
-- Anyone can call request_trial (it only inserts, nothing can be read back);
-- it is limited per number and in total, and tells the developer's phone.
alter table public.leads add column if not exists source text not null default '';
alter table public.leads add column if not exists started_on date;

create or replace function public.request_trial(
  p_first text, p_last text, p_shop text, p_country text, p_city text, p_phone text
) returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_first text := trim(regexp_replace(coalesce(p_first, ''), '[[:cntrl:][:space:]]+', ' ', 'g'));
  v_last text := trim(regexp_replace(coalesce(p_last, ''), '[[:cntrl:][:space:]]+', ' ', 'g'));
  v_shop text := trim(regexp_replace(coalesce(p_shop, ''), '[[:cntrl:][:space:]]+', ' ', 'g'));
  v_country text := trim(regexp_replace(coalesce(p_country, ''), '[[:cntrl:][:space:]]+', ' ', 'g'));
  v_city text := trim(regexp_replace(coalesce(p_city, ''), '[[:cntrl:][:space:]]+', ' ', 'g'));
  v_phone text := coalesce(p_phone, '');
begin
  if char_length(v_first) not between 1 and 40 or char_length(v_last) not between 1 and 40
     or char_length(v_shop) not between 2 and 60 or char_length(v_country) not between 2 and 30
     or char_length(v_city) not between 2 and 40 or v_phone !~ '^\+[1-9][0-9]{7,14}$' then
    raise exception 'invalid' using errcode = '22023';
  end if;
  -- One request at a time, so the limits below cannot be raced.
  perform pg_advisory_xact_lock(hashtext('request_trial'));
  if exists (select 1 from public.leads l where l.source = 'trial' and l.phone = v_phone
             and l.created_at > now() - interval '1 day') then
    return true;
  end if;
  if (select count(*) from public.leads l where l.source = 'trial' and l.created_at > now() - interval '1 hour') >= 20
     or (select count(*) from public.leads l where l.source = 'trial' and l.created_at > now() - interval '1 day') >= 60 then
    raise exception 'busy' using errcode = '54000';
  end if;
  insert into public.leads (name, phone, note, source) values (
    v_shop, v_phone,
    concat_ws(' · ', 'طلب تجربة ٧ أيام', v_city, v_country, v_first || ' ' || v_last),
    'trial');
  -- A notification to the developer, at most one every ten minutes.
  begin
    if not exists (select 1 from public.push_log l where l.direction = 'trial' and l.at > now() - interval '10 minutes') then
      insert into public.push_log (direction) values ('trial');
      perform net.http_post(
        url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/push',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
        body := jsonb_build_object('title', 'طلب تجربة جديد', 'text', v_shop || ' · ' || v_city),
        timeout_milliseconds := 10000);
    end if;
  exception when others then null;  -- the request is saved even if the notification fails
  end;
  return true;
end $$;
revoke all on function public.request_trial(text, text, text, text, text, text) from public;
grant execute on function public.request_trial(text, text, text, text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';
