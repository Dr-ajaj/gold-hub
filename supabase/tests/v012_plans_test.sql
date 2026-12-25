-- Local test of v012 on plain Postgres 16. Load first: local_stub.sql, ext_stub.sql
-- (cron, net, vault), v001, v003, v009, v010, v012.
\set ON_ERROR_STOP 1
insert into auth.users values ('00000000-0000-0000-0000-000000000001','dev@example.com',now()),
 ('00000000-0000-0000-0000-000000000002','stranger@example.com',now());
insert into public.developers values ('dev@example.com') on conflict do nothing;
insert into public.shops(id,name,country,license_until) values
 ('a','محل أ','SA',null),('b','محل ب','SA','2027-01-12'),('c','محل ج','SA','2027-01-30'),('d','محل د','SY',null),('e','محل هـ','SA','2027-01-09');
insert into public.billing(shop_id,next_due,kind) values ('a','2027-01-12','monthly'),('b','2027-01-13','monthly'),('e',null,'once');
do $$
declare r text;
begin
  select string_agg(shop_id || ':' || title || ':' || body, '|' order by shop_id) into r from private.subscription_reminders('2027-01-10');
  assert r = 'a:الاشتراك الشهري · محل أ:باقي يومان|b:الاشتراك الشهري · محل ب:باقي يومان|e:الاشتراك · محل هـ:انتهى أمس', r;
  assert (select count(*) from private.subscription_reminders('2027-01-06')) = 1, 'day 3 only for e';
  assert (select count(*) from private.subscription_reminders('2027-06-01')) = 0, 'silent long after';
  assert private.days_left_ar(0) = 'ينتهي اليوم' and private.days_left_ar(7) = 'باقي 7 أيام' and private.days_left_ar(-3) = 'انتهى منذ 3 أيام';
  assert private.send_subscription_reminders() >= 0;
  assert (select count(*) from public.plans) = 4;
  assert (select count(*) from cron.job where name = 'subscription-reminders-daily') = 1;
end $$;
-- developer
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
insert into public.shop_plans(shop_id,plan_id) values ('a','pro');
insert into public.shop_profiles(shop_id,map_url) values ('a','https://maps.app.goo.gl/x');
do $$ begin
  assert (select count(*) from public.plans) = 4;
  begin delete from public.plans where id = 'pro'; assert false, 'used plan deleted';
  exception when foreign_key_violation then null; end;
  begin insert into public.shop_profiles(shop_id,map_url) values ('b','javascript:x'); assert false, 'bad link kept';
  exception when check_violation then null; end;
  begin perform private.send_subscription_reminders(); assert false, 'app can send';
  exception when insufficient_privilege then null; end;
end $$;
-- stranger
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ begin
  assert (select count(*) from public.plans) = 0 and (select count(*) from public.shop_plans) = 0
     and (select count(*) from public.shop_profiles) = 0, 'stranger sees rows';
  begin insert into public.plans(name) values ('x'); assert false, 'stranger wrote';
  exception when insufficient_privilege then null; end;
end $$;
reset role; set role anon;
do $$ begin
  begin perform count(*) from public.plans; assert false, 'anon reads';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
select 'v012 OK';
