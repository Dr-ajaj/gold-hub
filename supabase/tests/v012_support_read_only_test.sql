-- After local_stub.sql + v001..v012. Any failed check raises.
\set ON_ERROR_STOP 1
grant usage on schema private to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
insert into auth.users values ('00000000-0000-0000-0000-0000000000a1','admin@example.com',now()),('00000000-0000-0000-0000-0000000000a2','help@example.com',now());
insert into public.developers(email, role) values ('admin@example.com','admin'),('help@example.com','support');
insert into public.shops(id,name,country) values ('t_shop','محل','SA') on conflict do nothing;
insert into public.crash_reports(shop_id,fingerprint,kind) values ('t_shop','0a0b0c0d','x');
insert into public.push_shop_keys(shop_id,secret_hash) values ('t_shop', repeat('a',64));
create function public.t_refused(q text) returns boolean language plpgsql as $$
declare n int; begin execute q; get diagnostics n = row_count; return n = 0;
exception when insufficient_privilege then return true; end $$;
create function public.t_ok(c boolean, m text) returns void language plpgsql as $$
begin if c is not true then raise exception 'FAILED: %', m; end if; raise notice 'ok %', m; end $$;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a2';
select t_ok((select count(*) = 1 from crash_reports), 'support reads crash reports');
select t_ok(t_refused('update crash_reports set resolved_at = now()'), 'support cannot resolve');
select t_ok(t_refused('delete from crash_reports'), 'support cannot delete reports');
select t_ok(t_refused($q$insert into shop_handoff(shop_id,wire) values ('t_shop','site')$q$), 'support cannot write handoff');
select t_ok(t_refused($q$update push_shop_keys set secret_hash = repeat('b',64)$q$), 'support cannot change push keys');
select t_ok(not t_refused($q$insert into push_devices(token,platform) values (repeat('t',30),'web')$q$), 'support registers own phone');
select t_ok(t_refused('delete from push_devices'), 'support cannot delete phones');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select t_ok(not t_refused('update crash_reports set resolved_at = now()'), 'admin resolves');
select t_ok(not t_refused($q$insert into shop_handoff(shop_id,wire) values ('t_shop','site')$q$), 'admin writes handoff');
select t_ok(not t_refused($q$update push_shop_keys set secret_hash = repeat('b',64)$q$), 'admin changes push keys');
select t_ok(not t_refused('delete from push_devices'), 'admin deletes phones');
update hub_settings set value = 'true' where key = 'read_only';
select t_ok(t_refused('delete from crash_reports'), 'read-only mode stops the admin too');
reset role; reset request.jwt.claim.sub; set role anon;
select t_ok(public.report_crashes('t_shop','[{"fingerprint":"0a0b0c0d","kind":"k"}]') = 1, 'shops still report');
