-- Local test of v016 on plain Postgres 16. Load first: local_stub.sql,
-- ext_stub.sql, v001, v003, v004, v006, v007_crash, v009, v010, v011, v016.
\set ON_ERROR_STOP 1
insert into auth.users values ('00000000-0000-0000-0000-000000000001','admin@example.com',now()),
 ('00000000-0000-0000-0000-000000000002','support@example.com',now());
insert into public.developers(email, role) values ('admin@example.com','admin'),('support@example.com','support');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ begin
  assert (public.hub_server_status() ->> 'db_bytes')::bigint > 0, 'size';
  begin perform public.hub_server_clean(array['push']); assert false, 'support cleaned';
  exception when insufficient_privilege then null; end;
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $$ begin
  assert (public.hub_server_clean(array['crashes','push','jobs']) ->> 'total') is not null, 'admin clean';
  begin perform public.hub_server_clean(array['shops']); assert false, 'bad item';
  exception when invalid_parameter_value then null; end;
end $$;
reset role;
select 'v016 OK';
