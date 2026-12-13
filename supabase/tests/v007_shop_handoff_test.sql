-- Local test of v007 on plain Postgres 16 (after local_stub.sql + v001 + v007).
-- Expected: dev sees/writes, bad wire + unknown shop refused, stranger sees 0 and is refused, anon denied, cascade on shop delete.
\set ON_ERROR_STOP 0
insert into auth.users values ('00000000-0000-0000-0000-000000000001','dr.mohammedajaj@gmail.com',now()),
 ('00000000-0000-0000-0000-000000000002','stranger@example.com',now());
insert into public.shops(id,name,country) values ('dar_dahab','دار دهب','SY'),('gold_riyadh','محل تجربة','SA');
-- developer
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
insert into public.shop_handoff(shop_id,wire,done) values ('gold_riyadh','folder',true);
insert into public.shop_handoff(shop_id,wire,done,note) values ('gold_riyadh','server',false,'بانتظار الإيميل')
  on conflict (shop_id,wire) do update set done=excluded.done, note=excluded.note, updated_at=now();
insert into public.shop_handoff(shop_id,wire,done) values ('gold_riyadh','server',true)
  on conflict (shop_id,wire) do update set done=excluded.done, updated_at=now();
select 'DEV sees', count(*) from public.shop_handoff;
select 'DEV row', wire, done, note from public.shop_handoff order by wire;
insert into public.shop_handoff(shop_id,wire) values ('gold_riyadh','bogus');  -- expect check error
insert into public.shop_handoff(shop_id,wire) values ('no_shop','folder');    -- expect fk error
-- stranger
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select 'STRANGER sees', count(*) from public.shop_handoff;
insert into public.shop_handoff(shop_id,wire) values ('gold_riyadh','site'); -- expect RLS error
update public.shop_handoff set done=false; select 'STRANGER updated rows hidden';
-- anon
reset role; set role anon; reset request.jwt.claim.sub;
select 'ANON sees', count(*) from public.shop_handoff; -- expect permission denied
reset role;
select 'FINAL', wire, done from public.shop_handoff order by wire;
delete from public.shops where id='gold_riyadh'; select 'CASCADE left', count(*) from public.shop_handoff;
