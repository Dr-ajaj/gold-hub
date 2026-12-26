-- Local test of v016 on plain Postgres 16. Load first: local_stub.sql,
-- ext_stub.sql, all migrations up to v016.
\set ON_ERROR_STOP 1
begin;
delete from public.shops;
do $$ begin
  assert private.morning_summary('2027-01-10') is null, 'nothing to say';
end $$;
insert into public.shops(id,name,country) values ('a','محل أ','SA'),('b','محل ب','SY');
insert into public.billing(shop_id,next_due) values ('a','2027-01-08'),('b','2027-01-10');
do $$
declare r text := private.morning_summary('2027-01-10');
begin
  assert r = 'دفعات متأخرة: 1 · دفعات اليوم: 1 · محلات بلا نسخة حديثة: 2', r;
  assert (select count(*) from cron.job where name = 'morning-summary-daily') = 1;
end $$;
rollback;
select 'v016 ok';
