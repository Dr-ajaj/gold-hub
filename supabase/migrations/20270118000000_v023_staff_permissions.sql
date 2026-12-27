-- v023: people who work in the hub with him, each with chosen buttons.
-- The admin keeps every right. Anyone else reads and writes only what is on
-- their list (private.can), only for their shops, and nothing by default.
-- For a shop's own server the hub signs a short ticket (shop_ticket); the
-- employee never gets an account there. Safe to run twice.

alter table public.developers
  add column if not exists kind text not null default 'custom',
  add column if not exists perms text[] not null default '{}',
  add column if not exists shops text[],                       -- null = all
  add column if not exists paused boolean not null default false;
alter table public.developers drop constraint if exists developers_perms_known;
alter table public.developers add constraint developers_perms_known check (perms <@ array[
  'chat.read','chat.reply','chat.staff','chat.close',
  'shop.status','shop.notes','shop.info','shop.message','shop.theme',
  'members.requests','members.edit','members.block',
  'devices.decide','devices.rules',
  'tools.switches','tools.package','tools.news',
  'license.extend','money.view','money.pay','money.edit',
  'care.crashes','care.servers','care.backup','care.push',
  'office.leads','office.templates']);

-- ---------------------------------------------------------------- who may what

create or replace function private.is_developer() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.developers d
    join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and u.email_confirmed_at is not null and not (d.paused and d.role <> 'admin')
  ) and private.second_code_ok();
$$;

-- p_shop null = does this person have the button at all.
create or replace function private.can(p_key text, p_shop text default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_admin() or (private.is_developer() and exists (
    select 1 from public.developers d join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and p_key = any (d.perms)
      and (p_shop is null or d.shops is null or p_shop = any (d.shops))));
$$;

create or replace function private.sees_shop(p_shop text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_admin() or (private.is_developer() and exists (
    select 1 from public.developers d join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and (d.shops is null or p_shop = any (d.shops))));
$$;

create or replace function private.hub_read_only() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select (value #>> '{}')::boolean from public.hub_settings where key = 'read_only'), false);
$$;

-- The same for a change: nobody changes anything in read-only mode.
create or replace function private.can_do(p_key text, p_shop text default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.can(p_key, p_shop) and not private.hub_read_only();
$$;

create or replace function private.is_staff() returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_developer() and not private.is_admin();
$$;

revoke all on function private.can(text, text), private.can_do(text, text), private.sees_shop(text),
  private.hub_read_only(), private.is_staff() from public;
grant execute on function private.can(text, text), private.can_do(text, text), private.sees_shop(text),
  private.hub_read_only(), private.is_staff() to authenticated;

-- ---------------------------------------------------------------- the tables
-- Every old policy of these tables goes; what is not named below is the
-- admin's alone.
do $$
declare p record;
begin
  for p in select policyname, tablename from pg_policies where schemaname = 'public'
  loop execute format('drop policy %I on public.%I', p.policyname, p.tablename); end loop;
  for p in select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
             and policyname like 'contract\_files\_%'
  loop execute format('drop policy %I on storage.objects', p.policyname); end loop;
  -- The admin, everywhere.
  for p in select c.relname as t from pg_class c where c.relnamespace = 'public'::regnamespace
             and c.relkind = 'r' and c.relrowsecurity
  loop
    execute format('create policy %I on public.%I for select to authenticated using (private.is_admin())', p.t || '_admin_read', p.t);
    execute format('create policy %I on public.%I for insert to authenticated with check (private.can_write())', p.t || '_admin_ins', p.t);
    execute format('create policy %I on public.%I for update to authenticated using (private.can_write()) with check (private.can_write())', p.t || '_admin_upd', p.t);
    execute format('create policy %I on public.%I for delete to authenticated using (private.can_write())', p.t || '_admin_del', p.t);
  end loop;
end $$;

-- Switching read-only mode off, the team, and the admin's own phones and log
-- must work while read-only mode is on.
drop policy hub_settings_admin_ins on public.hub_settings;
drop policy hub_settings_admin_upd on public.hub_settings;
drop policy hub_settings_admin_del on public.hub_settings;
create policy hub_settings_admin on public.hub_settings for all to authenticated
  using (private.is_admin()) with check (private.is_admin());
drop policy developers_admin_ins on public.developers;
drop policy developers_admin_upd on public.developers;
drop policy developers_admin_del on public.developers;
create policy developers_admin on public.developers for all to authenticated
  using (private.is_admin()) with check (private.is_admin());
create policy developers_self on public.developers for select to authenticated
  using (private.is_developer() and email = lower(coalesce(auth.jwt() ->> 'email', '')));
drop policy push_devices_admin_ins on public.push_devices;
drop policy push_devices_admin_upd on public.push_devices;
drop policy push_devices_admin_del on public.push_devices;
create policy push_devices_admin on public.push_devices for all to authenticated
  using (private.is_admin()) with check (private.is_admin());

-- The log: everyone's own steps go in, only the admin reads it, nobody edits it.
drop policy audit_log_admin_ins on public.audit_log;
drop policy audit_log_admin_upd on public.audit_log;
drop policy audit_log_admin_del on public.audit_log;
create policy audit_log_add on public.audit_log for insert to authenticated with check (private.is_developer());
create or replace function private.audit_actor() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null then
    new.actor_email := lower(coalesce(auth.jwt() ->> 'email', ''));
    new.at := now();
  end if;
  return new;
end $$;
drop trigger if exists audit_actor on public.audit_log;
create trigger audit_actor before insert on public.audit_log for each row execute function private.audit_actor();

create policy shops_staff_read on public.shops for select to authenticated using (private.sees_shop(id));

do $$
declare r record;
begin
  for r in select * from (values
    -- table, what, any of these buttons
    ('shop_notes',    'select', '{shop.notes}'), ('shop_notes',    'insert', '{shop.notes}'),
    ('shop_visits',   'select', '{shop.notes}'), ('shop_visits',   'insert', '{shop.notes}'), ('shop_visits', 'update', '{shop.notes}'),
    ('shop_profiles', 'select', '{shop.info}'),  ('shop_profiles', 'insert', '{shop.info}'),  ('shop_profiles', 'update', '{shop.info}'),
    ('billing',       'select', '{money.view}'), ('billing',       'insert', '{money.pay,money.edit}'), ('billing', 'update', '{money.pay,money.edit}'),
    ('payments',      'select', '{money.view}'), ('payments',      'insert', '{money.pay}'),
    ('contracts',     'select', '{money.view}'), ('contracts',     'insert', '{money.edit}'), ('contracts', 'update', '{money.edit}'),
    ('shop_plans',    'select', '{money.view,tools.package,tools.switches}'), ('shop_plans', 'insert', '{tools.package}'), ('shop_plans', 'update', '{tools.package,tools.switches}'),
    ('crash_reports', 'select', '{care.crashes}'), ('crash_reports', 'update', '{care.crashes}'),
    ('shop_access',   'select', '{care.servers,shop.status}'),
    ('shop_pings',    'select', '{care.servers,shop.status}'), ('shop_pings', 'insert', '{care.servers}'), ('shop_pings', 'update', '{care.servers}'),
    ('shop_backups',  'select', '{care.backup}'), ('shop_backups',  'insert', '{care.backup}')
  ) v(t, op, keys) loop
    execute format('create policy %I on public.%I for %s to authenticated %s', r.t || '_staff_' || r.op, r.t, r.op, (
      select case r.op when 'select' then 'using (' || c || ')' when 'insert' then 'with check (' || c || ')'
                       else 'using (' || c || ') with check (' || c || ')' end
      from (select string_agg(format('private.%s(%L, shop_id)', case r.op when 'select' then 'can' else 'can_do' end, k), ' or ') as c
            from unnest(r.keys::text[]) k) x));
  end loop;
end $$;

create policy plans_staff_read on public.plans for select to authenticated using (private.can('money.view') or private.can('tools.package'));
create policy fx_rates_staff_read on public.fx_rates for select to authenticated using (private.can('money.view'));
create policy leads_staff on public.leads for select to authenticated using (private.can('office.leads'));
create policy leads_staff_ins on public.leads for insert to authenticated with check (private.can_do('office.leads'));
create policy leads_staff_upd on public.leads for update to authenticated using (private.can_do('office.leads')) with check (private.can_do('office.leads'));
create policy reminders_staff on public.reminders for select to authenticated using (private.can('office.leads'));
create policy reminders_staff_ins on public.reminders for insert to authenticated with check (private.can_do('office.leads'));
create policy reminders_staff_upd on public.reminders for update to authenticated using (private.can_do('office.leads')) with check (private.can_do('office.leads'));
create policy templates_staff_read on public.message_templates for select to authenticated using (private.can('office.templates') or private.can('chat.reply'));
create policy templates_staff_ins on public.message_templates for insert to authenticated with check (private.can_do('office.templates'));
create policy templates_staff_upd on public.message_templates for update to authenticated using (private.can_do('office.templates')) with check (private.can_do('office.templates'));
create policy templates_staff_del on public.message_templates for delete to authenticated using (private.can_do('office.templates'));
create policy changelog_staff_read on public.changelog for select to authenticated using (private.can('office.templates'));
create policy changelog_staff_ins on public.changelog for insert to authenticated with check (private.can_do('office.templates'));
create policy support_closed_staff_read on public.support_closed for select to authenticated using (private.can('chat.close'));
create policy support_closed_staff_ins on public.support_closed for insert to authenticated with check (private.can_do('chat.close'));

-- Signed contract files are named by their shop: <shop>/...
create policy contract_files_read on storage.objects for select to authenticated
  using (bucket_id = 'contracts' and private.can('money.view', split_part(name, '/', 1)));
create policy contract_files_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'contracts' and private.can_do('money.edit', split_part(name, '/', 1)));
create policy contract_files_del on storage.objects for delete to authenticated
  using (bucket_id = 'contracts' and private.can_write());

-- ---------------------------------------------------------------- one row, several buttons

-- The price needs money.edit, the owner's name and phone shop.info, and only
-- the admin turns a shop into a permanent one.
create or replace function private.guard_billing() returns trigger
language plpgsql security definer set search_path = '' as $$
declare o public.billing;
begin
  if not private.is_staff() then return new; end if;
  if tg_op = 'UPDATE' then o := old; end if;
  if (new.amount, new.currency, new.kind) is distinct from (o.amount, coalesce(o.currency, new.currency), o.kind)
     and not private.can('money.edit', new.shop_id) then
    raise exception 'not allowed: price' using errcode = '42501';
  end if;
  if new.kind = 'once' and o.kind is distinct from 'once' then
    raise exception 'not allowed: permanent' using errcode = '42501';
  end if;
  if (new.owner_name, new.owner_phone, new.shop_info) is distinct from (o.owner_name, o.owner_phone, o.shop_info)
     and not private.can('shop.info', new.shop_id) then
    raise exception 'not allowed: shop info' using errcode = '42501';
  end if;
  if new.next_due is distinct from o.next_due
     and not (private.can('money.pay', new.shop_id) or private.can('money.edit', new.shop_id)) then
    raise exception 'not allowed: next payment' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists billing_guard on public.billing;
create trigger billing_guard before insert or update on public.billing for each row execute function private.guard_billing();

create or replace function private.guard_contract() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- depth > 1: written by the billing row itself (v017), already checked there.
  if private.is_staff() and pg_trigger_depth() = 1 and new.permanent
     and not (tg_op = 'UPDATE' and old.permanent) then
    raise exception 'not allowed: permanent' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists contract_guard on public.contracts;
create trigger contract_guard before insert or update on public.contracts for each row execute function private.guard_contract();

create or replace function private.guard_shop_plan() returns trigger
language plpgsql security definer set search_path = '' as $$
declare o public.shop_plans; c public.plans; was numeric[]; now_ numeric[];
begin
  if not private.is_staff() then return new; end if;
  -- An upsert of a row that is there comes back here as its update.
  if tg_op = 'INSERT' and exists (select 1 from public.shop_plans where shop_id = new.shop_id) then return new; end if;
  if tg_op = 'UPDATE' then o := old; end if;
  -- «مفاتيح الأدوات» opens and closes tools inside the shop's package; which
  -- package it is belongs to «الباقة».
  if (new.plan_id is distinct from o.plan_id or (o.custom and not new.custom))
     and not private.can('tools.package', new.shop_id) then
    raise exception 'not allowed: package' using errcode = '42501';
  end if;
  -- A price of its own needs money.edit; a package's own price does not.
  if new.custom and not private.can('money.edit', new.shop_id) then
    select * into c from public.plans where id = new.plan_id;
    now_ := array[new.month_price, new.life_price];
    was := case when o.custom then array[o.month_price, o.life_price] end;
    if now_ is distinct from was and now_ is distinct from array[c.month_price, c.life_price] then
      raise exception 'not allowed: price' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists shop_plan_guard on public.shop_plans;
create trigger shop_plan_guard before insert or update on public.shop_plans for each row execute function private.guard_shop_plan();

-- A crash report is only marked as solved, never rewritten.
create or replace function private.guard_crash() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if private.is_staff() and (to_jsonb(new) - 'resolved_at') is distinct from (to_jsonb(old) - 'resolved_at') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists crash_guard on public.crash_reports;
create trigger crash_guard before update on public.crash_reports for each row execute function private.guard_crash();
revoke all on function private.guard_billing(), private.guard_contract(), private.guard_shop_plan(),
  private.guard_crash(), private.audit_actor() from public, anon, authenticated;

-- What an employee changes in the hub's own tables is written down by the
-- server itself (the shops' acts and the payments write their own lines).
create or replace function private.staff_log() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end);
begin
  if pg_trigger_depth() = 1 and private.is_staff() then
    insert into public.audit_log (action, shop_id, detail) values ('staff_' || tg_table_name, r ->> 'shop_id', jsonb_build_object('op', lower(tg_op)));
  end if;
  return null;
end $$;
revoke all on function private.staff_log() from public, anon, authenticated;
do $$
declare t text;
begin
  foreach t in array array['shop_notes', 'shop_visits', 'shop_profiles', 'billing', 'contracts', 'crash_reports', 'leads', 'reminders', 'message_templates', 'changelog'] loop
    execute format('drop trigger if exists staff_log on public.%I', t);
    execute format('create trigger staff_log after insert or update or delete on public.%I for each row execute function private.staff_log()', t);
  end loop;
end $$;

-- Owner's name and phone share a row with the price, so whoever has no
-- money.view reads and writes them here.
create or replace function private.shop_owner_info(p_shop text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.can('shop.info', p_shop) then raise exception 'not allowed' using errcode = '42501'; end if;
  return (select jsonb_build_object('shop_id', b.shop_id, 'owner_name', b.owner_name, 'owner_phone', b.owner_phone, 'shop_info', b.shop_info)
          from public.billing b where b.shop_id = p_shop);
end $$;
create or replace function private.shop_owner_info_set(p_shop text, p_info jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.can_do('shop.info', p_shop) then raise exception 'not allowed' using errcode = '42501'; end if;
  insert into public.billing as b (shop_id, owner_name, owner_phone, shop_info)
  values (p_shop, p_info ->> 'owner_name', p_info ->> 'owner_phone', p_info ->> 'shop_info')
  on conflict (shop_id) do update set
    owner_name = case when p_info ? 'owner_name' then excluded.owner_name else b.owner_name end,
    owner_phone = case when p_info ? 'owner_phone' then excluded.owner_phone else b.owner_phone end,
    shop_info = case when p_info ? 'shop_info' then excluded.shop_info else b.shop_info end,
    updated_at = now();
end $$;

-- ---------------------------------------------------------------- phones

alter table public.push_devices add column if not exists email text;
create or replace function private.push_register(p_token text, p_platform text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_developer() then raise exception 'not allowed' using errcode = '42501'; end if;
  insert into public.push_devices as d (token, platform, email, updated_at)
  values (p_token, p_platform, lower(auth.jwt() ->> 'email'), now())
  on conflict (token) do update set platform = excluded.platform, email = excluded.email, updated_at = now();
end $$;
-- Whose phones ring: the admin's always (rows from before v023 are the admin's),
-- an employee's only for what their buttons show. Asked by the push function.
-- mine = the admin's own, which get the words of the message; an employee's
-- phone is only told that there is one.
drop function if exists private.push_targets(text, text);
create function private.push_targets(p_kind text, p_shop text) returns table (token text, mine boolean)
language sql stable security definer set search_path = '' as $$
  select t.token, t.email is null or d.role is not distinct from 'admin' from public.push_devices t left join public.developers d on d.email = t.email
  where t.email is null or d.role = 'admin'
     or (d.email is not null and not d.paused and (d.shops is null or p_shop = any (d.shops))
         and case p_kind when 'support' then 'chat.read' when 'device' then 'devices.decide' end = any (d.perms));
$$;
revoke all on function private.push_targets(text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- tickets for the shops' servers

create or replace function private.staff_key_set(p_shop text, p_secret text) returns void
language plpgsql security definer set search_path = '' as $$
declare v uuid; n text := 'staff_key_' || p_shop;
begin
  if not private.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  if length(coalesce(p_secret, '')) not between 40 and 200 or not exists (select 1 from public.shops where id = p_shop) then
    raise exception 'bad request' using errcode = '22023';
  end if;
  select id into v from vault.secrets where name = n;
  if v is null then perform vault.create_secret(p_secret, n, 'signs the tickets of the hub staff for this shop');
  else perform vault.update_secret(v, p_secret); end if;
end $$;

create or replace function private.shop_ticket(p_shop text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_key text; d record; t text;
begin
  if not private.is_developer() or not private.sees_shop(p_shop) then raise exception 'not allowed' using errcode = '42501'; end if;
  select x.email, x.name, x.perms into d from public.developers x join auth.users u on lower(u.email) = x.email
   where u.id = auth.uid() and x.role <> 'admin';
  if d.email is null then raise exception 'staff only' using errcode = '42501'; end if;
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'staff_key_' || p_shop;
  if v_key is null then raise exception 'shop not linked' using errcode = 'P0002'; end if;
  t := jsonb_build_object('v', 1, 'shop', p_shop, 'email', d.email, 'name', d.name, 'keys', to_jsonb(d.perms),
    'ro', private.hub_read_only(), 'exp', floor(extract(epoch from now()))::bigint + 600)::text;
  return jsonb_build_object('ticket', t, 'sig', encode(extensions.hmac(t, v_key, 'sha256'), 'hex'), 'seconds', 600);
end $$;

-- ---------------------------------------------------------------- the staff page

create or replace function private.staff_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  return jsonb_build_object(
    'people', coalesce((select jsonb_agg(jsonb_build_object('email', d.email, 'name', d.name, 'role', d.role, 'kind', d.kind,
        'perms', d.perms, 'shops', d.shops, 'paused', d.paused,
        'ready', u.email_confirmed_at is not null, 'last_in', u.last_sign_in_at) order by d.role, d.created_at)
      from public.developers d left join auth.users u on lower(u.email) = d.email), '[]'::jsonb),
    'linked', coalesce((select jsonb_agg(s.id) from public.shops s
      where exists (select 1 from vault.secrets v where v.name = 'staff_key_' || s.id)), '[]'::jsonb),
    'recent', coalesce((select jsonb_agg(to_jsonb(x)) from (
      select a.at, a.action, a.shop_id, d.name, d.email from public.audit_log a
      join public.developers d on d.email = a.actor_email and d.role <> 'admin'
      order by a.at desc limit 20) x), '[]'::jsonb));
end $$;

create or replace function public.hub_whoami() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'developer', private.is_developer(),
    'admin', private.is_admin(),
    'read_only', case when private.is_admin() then not private.can_write() else private.hub_read_only() end)
  || coalesce((select jsonb_build_object('name', d.name, 'perms', d.perms, 'shops', d.shops) from public.developers d
       where not private.is_admin() and d.email = lower(coalesce(auth.jwt() ->> 'email', ''))), '{}'::jsonb);
$$;

create or replace function private.hub_server_status() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.can('care.servers') then raise exception 'not allowed' using errcode = '42501'; end if;
  return jsonb_build_object('db_bytes', pg_database_size(current_database()), 'limit_bytes', 524288000);
end $$;

create or replace function public.shop_owner_info(p_shop text) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.shop_owner_info(p_shop); $$;
create or replace function public.shop_owner_info_set(p_shop text, p_info jsonb) returns void
language sql security invoker set search_path = '' as $$ select private.shop_owner_info_set(p_shop, p_info); $$;
create or replace function public.push_register(p_token text, p_platform text) returns void
language sql security invoker set search_path = '' as $$ select private.push_register(p_token, p_platform); $$;
create or replace function public.staff_key_set(p_shop text, p_secret text) returns void
language sql security invoker set search_path = '' as $$ select private.staff_key_set(p_shop, p_secret); $$;
create or replace function public.shop_ticket(p_shop text) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.shop_ticket(p_shop); $$;
create or replace function public.staff_list() returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.staff_list(); $$;
do $$
declare f text;
begin
  foreach f in array array['shop_owner_info(text)', 'shop_owner_info_set(text,jsonb)', 'push_register(text,text)',
    'staff_key_set(text,text)', 'shop_ticket(text)', 'staff_list()'] loop
    execute format('revoke all on function private.%s from public, anon', f);
    execute format('grant execute on function private.%s to authenticated', f);
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
notify pgrst, 'reload schema';
