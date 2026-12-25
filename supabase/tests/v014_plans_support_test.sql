-- Local test of v014 on plain Postgres 16. Load first: local_stub.sql,
-- ext_stub.sql, v001, v003, v004, v009, v010, v011, v012_plans, v014.
\set ON_ERROR_STOP 1
insert into auth.users values ('00000000-0000-0000-0000-000000000001','admin@example.com',now()),
 ('00000000-0000-0000-0000-000000000002','support@example.com',now());
insert into public.developers(email, role) values ('admin@example.com','admin'),('support@example.com','support');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ declare n int; begin
  assert (select count(*) from public.plans) = 4, 'support reads';
  update public.plans set month_price = 1; get diagnostics n = row_count; assert n = 0, 'support changed prices';
  begin insert into public.plans(name) values ('x'); assert false, 'support added';
  exception when insufficient_privilege then null; end;
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $$ declare n int; begin
  update public.plans set month_price = 150 where id = 'basic'; get diagnostics n = row_count; assert n = 1, 'admin blocked';
end $$;
reset role;
select 'v014 OK';
