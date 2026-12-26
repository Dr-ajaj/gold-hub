-- Local test of v017 on plain Postgres 16. Load first: local_stub.sql,
-- ext_stub.sql, v001, v002_dev_access, v003, v004, v008, v009, v010, v011, v012_plans.
\set ON_ERROR_STOP 1
create schema storage;
create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects (id serial primary key, bucket_id text, name text);
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant select, insert, delete on storage.objects to authenticated;
grant usage on all sequences in schema storage to authenticated;
\i supabase/migrations/20270112000000_v017_auto_contracts.sql
insert into auth.users values ('00000000-0000-0000-0000-000000000001','admin@example.com',now()),
 ('00000000-0000-0000-0000-000000000002','support@example.com',now());
insert into public.developers(email, role) values ('admin@example.com','admin'),('support@example.com','support');
insert into public.shops(id, name, country, server_url, server_public_key) values
  ('a','a','SA','https://a.example','k'), ('b','b','SY','https://b.example','k');
-- Supabase grants these by default.
grant select, insert, update, delete on all tables in schema public to authenticated;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
-- a manual contract of a shop without a package is left alone
insert into public.contracts(shop_id, starts_on, ends_on) values ('b','2026-01-01','2027-01-01');
insert into public.billing(shop_id, kind, next_due) values ('b','monthly','2027-02-01');
do $$ begin assert (select ends_on from public.contracts where shop_id='b') = '2027-01-01', 'manual changed'; end $$;
-- package + monthly: written by itself, the end follows the payment date
insert into public.billing(shop_id, kind, next_due) values ('a','monthly','2027-01-19');
insert into public.shop_plans(shop_id, plan_id) values ('a','pro');
do $$ begin assert (select auto and not permanent and ends_on = '2027-01-19' from public.contracts where shop_id='a'), 'monthly'; end $$;
update public.contracts set terms = 'x' where shop_id = 'a';
update public.billing set next_due = '2027-02-19' where shop_id = 'a';
do $$ begin assert (select ends_on = '2027-02-19' and terms = 'x' from public.contracts where shop_id='a'), 'renewal'; end $$;
update public.billing set kind = 'once' where shop_id = 'a';
do $$ begin assert (select permanent and ends_on is null from public.contracts where shop_id='a'), 'permanent'; end $$;
insert into storage.objects(bucket_id, name) values ('contracts','a/1.pdf');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ begin
  assert (select count(*) from storage.objects) = 1, 'support reads';
  begin insert into storage.objects(bucket_id, name) values ('contracts','a/2.pdf'); assert false, 'support added';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
select 'v017 OK';
