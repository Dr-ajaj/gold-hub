-- After local_stub.sql, ext_stub.sql, ext_stub_vault.sql + every migration.
-- Any failed check raises. Also: one employee per button, tried on everything.
\set ON_ERROR_STOP 1
\o /dev/null
grant usage on schema private to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000a1','admin@example.com',now()),
  ('00000000-0000-0000-0000-0000000000a2','help@example.com',now()),
  ('00000000-0000-0000-0000-0000000000a3','stranger@example.com',now());
insert into public.developers(email, role, name) values ('admin@example.com','admin','المدير'),('help@example.com','support','موظف');
insert into public.shops(id,name,country) values ('shop_a','أ','SA'),('shop_b','ب','SA');
insert into public.billing(shop_id,amount,currency,kind,owner_name,owner_phone) select id, 100, 'SAR', 'monthly', 'مالك', '0500' from shops;
insert into public.payments(shop_id,amount,currency) select id, 100, 'SAR' from shops;
insert into public.shop_notes(shop_id,body) select id,'x' from shops;
insert into public.expenses(title,amount,currency) values ('x',1,'USD');
insert into public.crash_reports(shop_id,fingerprint,kind) select id,'0a0b0c0d','x' from shops;
insert into public.leads(name) values ('x'); insert into public.shop_backups(shop_id,data) select id,'{}' from shops;
insert into public.plans(id,name,month_price) values ('p1','أ',50),('p2','ب',70) on conflict do nothing;
insert into public.shop_plans(shop_id,plan_id) values ('shop_a','p1');

create function public.t_n(q text) returns int language plpgsql as $$
declare n int; begin execute q; get diagnostics n = row_count; return n;
exception when insufficient_privilege then return 0; end $$;
create function public.t_ok(c boolean, m text) returns void language plpgsql as $$
begin if c is not true then raise exception 'FAILED: %', m; end if; end $$;
create function public.t_perms(p text[], s text[] default null) returns void language sql security definer as $$
  update public.developers set perms = p, shops = s where email = 'help@example.com' $$;
create function public.t_as(e text) returns void language sql as $$
  select set_config('request.jwt.claim.sub', (select id::text from auth.users where email = e), false),
         set_config('request.jwt.claims', json_build_object('email', e)::text, false) $$;
alter function public.t_as(text) security definer;

-- The admin loses nothing.
select t_as('admin@example.com'); set role authenticated;
select t_ok((hub_whoami() ->> 'admin')::boolean and not (hub_whoami() ->> 'read_only')::boolean, 'admin whoami');
do $$ declare t text; begin
  foreach t in array array['shops','billing','payments','shop_notes','expenses','crash_reports','leads','shop_backups','shop_plans'] loop
    perform t_ok(t_n('select 1 from ' || t) > 0, 'admin reads ' || t);
  end loop; end $$;
select t_ok(t_n($q$update billing set amount = 120, kind = 'once' where shop_id = 'shop_a'$q$) = 1, 'admin sets a permanent price');
select t_ok((select permanent from contracts where shop_id = 'shop_a'), 'the contract follows');
update billing set kind = 'monthly', amount = 100 where shop_id = 'shop_a';
select t_ok(t_n($q$insert into expenses(title,amount,currency) values ('y',1,'USD')$q$) = 1, 'admin adds an expense');
select staff_key_set('shop_a', repeat('k', 64));
select t_ok(staff_list() -> 'linked' = '["shop_a"]', 'linked list');

-- No buttons: only the shop names.
select t_as('help@example.com');
do $$ declare t text; begin
  foreach t in array array['billing','payments','contracts','shop_notes','shop_visits','shop_profiles','expenses','crash_reports','leads','reminders',
      'shop_backups','shop_plans','plans','message_templates','changelog','push_log','push_shop_keys','shop_handoff','audit_log','support_closed','shop_access','shop_pings','fx_rates'] loop
    perform t_ok(t_n('select 1 from ' || t) = 0, 'nobody without a button reads ' || t);
  end loop; end $$;
select t_ok(t_n('select 1 from shops') >= 2, 'shop names');
select t_ok(t_n('select 1 from developers') = 1, 'only their own row');
select t_ok(t_n($q$update developers set perms = array['money.view'], role = 'admin'$q$) = 0, 'cannot promote themselves');
select t_ok(t_n($q$update hub_settings set value = 'false'$q$) = 0, 'cannot touch read-only mode');
select t_ok(t_n($q$update shops set name = 'z'$q$) = 0 and t_n('delete from shops') = 0, 'cannot change or delete a shop');

-- Each button opens its own thing and nothing of the others'.
do $$
declare
  k text; r record; got boolean;
  all_keys text[] := array['chat.read','chat.reply','chat.staff','chat.close','shop.status','shop.notes','shop.info','shop.message','shop.theme',
    'members.requests','members.edit','members.block','devices.decide','devices.rules','tools.switches','tools.package','tools.news','license.extend',
    'money.view','money.pay','money.edit','care.crashes','care.servers','care.backup','care.push','office.leads','office.templates'];
begin
  foreach k in array all_keys loop
    perform t_perms(array[k]);
    for r in select * from (values
      ('select 1 from billing', '{money.view}'), ('select 1 from payments', '{money.view}'), ('select 1 from contracts', '{money.view}'),
      ('select 1 from shop_notes', '{shop.notes}'), ('select 1 from crash_reports', '{care.crashes}'), ('select 1 from leads', '{office.leads}'),
      ('select 1 from shop_backups', '{care.backup}'), ('select 1 from shop_plans', '{money.view,tools.package,tools.switches}'), ('select 1 from expenses', '{}'),
      ('select 1 from audit_log', '{}'), ('select 1 from push_log', '{}'), ('select 1 from push_shop_keys', '{}'),
      ($q$insert into payments(shop_id,amount,currency) values ('shop_a',1,'SAR')$q$, '{money.pay}'),
      ($q$insert into shop_notes(shop_id,body) values ('shop_a','n')$q$, '{shop.notes}'),
      ($q$insert into expenses(title,amount,currency) values ('z',1,'USD')$q$, '{}'),
      ($q$insert into leads(name) values ('z')$q$, '{office.leads}'),
      ($q$insert into message_templates(title,body) values ('z','z')$q$, '{office.templates}'),
      ($q$insert into support_closed(shop_name) values ('z')$q$, '{chat.close}'),
      ($q$delete from payments$q$, '{}'), ($q$delete from shop_notes$q$, '{}'), ($q$delete from leads$q$, '{}'), ($q$delete from shop_backups$q$, '{}'),
      ($q$update shops set license_until = null$q$, '{}'), ($q$insert into plans(name) values ('z')$q$, '{}'), ($q$update plans set name = name$q$, '{}'),
      ($q$select shop_owner_info('shop_a')$q$, '{shop.info}'),
      ($q$select shop_owner_info_set('shop_a','{"owner_phone":"0599"}')$q$, '{shop.info}'),
      ($q$select hub_server_status()$q$, '{care.servers}'), ($q$select hub_server_clean(array['push'])$q$, '{}'),
      ($q$select staff_list()$q$, '{}'), ($q$select staff_key_set('shop_a', repeat('z',64))$q$, '{}')
    ) v(q, keys) loop
      got := t_n(r.q) > 0;
      if got is distinct from (k = any (r.keys::text[])) then raise exception 'FAILED: % with % gave %', r.q, k, got; end if;
    end loop;
  end loop;
end $$;

-- One row, several buttons.
select t_perms(array['money.view','money.pay']);
select t_ok(t_n($q$update billing set next_due = current_date + 30 where shop_id = 'shop_a'$q$) = 1, 'a payment moves the next date');
select t_ok(t_n($q$update billing set amount = 1 where shop_id = 'shop_a'$q$) = 0, 'but not the price');
select t_ok(t_n($q$update billing set owner_phone = '1' where shop_id = 'shop_a'$q$) = 0, 'nor the phone');
select t_perms(array['money.view','money.edit']);
select t_ok(t_n($q$update billing set amount = 90 where shop_id = 'shop_a'$q$) = 1, 'the price button changes the price');
select t_ok(t_n($q$update billing set kind = 'once' where shop_id = 'shop_a'$q$) = 0, 'never permanent');
select t_ok(t_n($q$update contracts set permanent = true where shop_id = 'shop_a'$q$) = 0, 'nor a permanent contract');
select t_ok(t_n($q$update contracts set terms = 'x' where shop_id = 'shop_a'$q$) = 1, 'contract notes');
select t_perms(array['tools.package']);
select t_ok(t_n($q$update shop_plans set plan_id = 'p2' where shop_id = 'shop_a'$q$) = 1, 'package');
select t_ok(t_n($q$update shop_plans set custom = true, month_price = 1 where shop_id = 'shop_a'$q$) = 0, 'not its price');
select t_ok(t_n($q$update shop_plans set custom = true, month_price = 70 where shop_id = 'shop_a'$q$) = 1, 'the package''s own price');
select t_perms(array['tools.switches']);
select t_ok(t_n($q$update shop_plans set plan_id = 'p1' where shop_id = 'shop_a'$q$) = 0, 'a switch is not the package');
select t_ok(t_n($q$update shop_plans set custom = false where shop_id = 'shop_a'$q$) = 0, 'nor back to it');
select t_ok(t_n($q$update shop_plans set features = '{x}' where shop_id = 'shop_a'$q$) = 1, 'a tool of the shop');
select t_perms(array['tools.package']);
select t_ok(t_n($q$insert into shop_plans(shop_id,plan_id) values ('shop_a','p1') on conflict (shop_id) do update set plan_id = excluded.plan_id, custom = false, month_price = null$q$) = 1, 'package by upsert');
select t_perms(array['money.view','money.pay']);
select t_ok(t_n($q$insert into billing(shop_id,next_due) values ('shop_a', current_date) on conflict (shop_id) do update set next_due = excluded.next_due$q$) = 1, 'next date by upsert');
select t_ok(t_n($q$insert into billing(shop_id,amount) values ('shop_a', 5) on conflict (shop_id) do update set amount = excluded.amount$q$) = 0, 'no price by upsert');
select t_perms(array['care.crashes']);
select t_ok(t_n($q$update crash_reports set resolved_at = now()$q$) >= 2, 'marks crashes');
select t_ok(t_n($q$update crash_reports set message = 'x'$q$) = 0, 'cannot rewrite them');

-- The server writes down what they changed here, under their own name.
reset role;
select t_ok((select count(*) > 0 from audit_log where action = 'staff_billing' and shop_id = 'shop_a' and actor_email = 'help@example.com'), 'a line for the billing change');
select t_ok((select count(*) = 0 from audit_log where action like 'staff_%' and actor_email is distinct from 'help@example.com'), 'none for the admin');
set role authenticated;

-- Chosen shops only.
select t_perms(array['shop.notes','money.view'], array['shop_b']);
select t_ok(t_n('select 1 from shops') = 1 and t_n('select distinct shop_id from shop_notes') = 1, 'one shop only');
select t_ok(t_n($q$insert into shop_notes(shop_id,body) values ('shop_a','n')$q$) = 0, 'not the other shop');
select t_ok(t_n($q$select shop_ticket('shop_a')$q$) = 0, 'no ticket for the other shop');

-- The log says who really did it.
insert into audit_log(actor_email, action) values ('admin@example.com', 'forged');
reset role; select t_ok((select actor_email from audit_log where action = 'forged') = 'help@example.com', 'the log keeps the real name'); set role authenticated;

-- Tickets.
select t_perms(array['chat.read','chat.reply']);
select t_ok((select x ->> 'sig' = encode(extensions.hmac(x ->> 'ticket', repeat('k',64), 'sha256'),'hex')
   and (x ->> 'ticket')::jsonb -> 'keys' = '["chat.read","chat.reply"]' and ((x ->> 'ticket')::jsonb ->> 'exp')::bigint > extract(epoch from now())
  from (select shop_ticket('shop_a') x) y), 'signed ticket');
do $$ begin perform shop_ticket('shop_b'); raise exception 'FAILED: unlinked shop'; exception when no_data_found then null; end $$;

-- Phones.
select push_register(repeat('s',30), 'web');
select t_as('admin@example.com'); select push_register(repeat('a',30), 'web'); reset role;
select t_ok((select count(*) = 2 from private.push_targets('support','shop_a')), 'chat rings both');
select t_ok((select count(*) = 1 from private.push_targets('device','shop_a')), 'a new device rings the admin only');
select t_ok((select count(*) = 1 from private.push_targets('crash','shop_a')), 'a crash too');

-- Read-only mode, pause, removal.
set role authenticated; update hub_settings set value = 'true' where key = 'read_only';
select t_as('help@example.com'); select t_perms(array['shop.notes']);
select t_ok(t_n($q$insert into shop_notes(shop_id,body) values ('shop_a','n')$q$) = 0 and t_n('select 1 from shop_notes') > 0, 'read-only mode');
select t_ok((shop_ticket('shop_a') ->> 'ticket')::jsonb ->> 'ro' = 'true', 'and in the ticket');
select t_as('admin@example.com'); update hub_settings set value = 'false' where key = 'read_only';
update developers set paused = true where email = 'help@example.com';
select t_as('help@example.com');
select t_ok(not (hub_whoami() ->> 'developer')::boolean and t_n('select 1 from shop_notes') = 0 and t_n('select 1 from shops') = 0, 'paused');
select t_ok(t_n($q$select shop_ticket('shop_a')$q$) = 0, 'paused: no ticket');
select t_as('stranger@example.com');
select t_ok(t_n('select 1 from shops') = 0 and t_n('select 1 from developers') = 0 and t_n($q$select shop_ticket('shop_a')$q$) = 0, 'a stranger');
reset role; set role anon;
select t_ok(t_n($q$select public.shop_ticket('shop_a')$q$) = 0 and t_n($q$select public.staff_list()$q$) = 0, 'nobody signed in');
select t_ok(public.report_crashes('shop_a','[{"fingerprint":"0a0b0c0d","kind":"k"}]') = 1, 'shops still report');
\o
\echo ALL OK v023
