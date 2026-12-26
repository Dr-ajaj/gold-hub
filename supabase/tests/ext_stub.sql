create schema cron; create table cron.job(name text, sched text, cmd text);
create function cron.schedule(a text,b text,c text) returns bigint language sql as $$ insert into cron.job values(a,b,c); select 1::bigint $$;
create schema net; create function net.http_post(url text, headers jsonb, body jsonb, timeout_milliseconds int) returns bigint language sql as $$ select 1::bigint $$;
create schema vault; create view vault.decrypted_secrets as select 'access_cron_secret'::text name,'x'::text decrypted_secret;
create table net._http_response(id bigint, status_code int, created timestamptz default now());
