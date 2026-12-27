-- For v023+: a writable Vault and pgcrypto. After ext_stub.sql.
create schema if not exists extensions; create extension if not exists pgcrypto schema extensions;
drop view vault.decrypted_secrets;
create table vault.secrets (id uuid primary key default gen_random_uuid(), name text unique, description text, secret text);
insert into vault.secrets (name, secret) values ('access_cron_secret', 'x');
create view vault.decrypted_secrets as select id, name, secret as decrypted_secret from vault.secrets;
create function vault.create_secret(text, text default null, text default '') returns uuid language sql as $$
  insert into vault.secrets (secret, name, description) values ($1, $2, $3) returning id $$;
create function vault.update_secret(uuid, text) returns void language sql as $$ update vault.secrets set secret = $2 where id = $1 $$;
alter table auth.users add column if not exists last_sign_in_at timestamptz;
create schema if not exists storage;
create table if not exists storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table if not exists storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text);
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated; grant all on storage.objects to authenticated;
grant usage on schema extensions to anon, authenticated;
