-- Hourly run of check-dev-access (minute 7). The anon key is public.
create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;
select cron.schedule('check-dev-access-hourly', '7 * * * *', $$
  select net.http_post(
    url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/check-dev-access',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'access_cron_secret')),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000);
$$);
