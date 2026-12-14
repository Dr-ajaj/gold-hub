-- Applied live on 2026-12-08 (copied exactly from the live migration history).
-- The bearer token below is the project's public anon key; the real guard is x-cron-secret from Vault.
create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;
select cron.schedule('fetch-prices-15m', '*/15 * * * *', $$
  select net.http_post(
    url := 'https://izvrjdxmwscsieykrrgl.supabase.co/functions/v1/fetch-prices',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml6dnJqZHhtd3Njc2lleWtycmdsIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY0OTExODUsImV4cCI6MjExMjA2NzE4NX0.LpH5vhrMz76ZPlqGlp9jSwAgRG1TAL3rhT-Y17zB30M',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'prices_cron_secret')),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000);
$$);
