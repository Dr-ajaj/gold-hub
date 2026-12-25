-- v014: support staff (role 'support', read only since v004) could still write
-- three tables made after v004: crash reports, the handoff file and the shops'
-- push keys. Same rule as every other table now: the team reads, an admin
-- writes, and not while read-only mode is on.
-- A phone still registers itself for notifications, whoever holds it.

drop policy if exists crash_reports_dev on public.crash_reports;
drop policy if exists shop_handoff_dev_all on public.shop_handoff;
drop policy if exists push_keys_dev on public.push_shop_keys;

do $$
declare t text;
begin
  foreach t in array array['crash_reports', 'shop_handoff', 'push_shop_keys'] loop
    execute format('create policy %I on public.%I for select to authenticated using (private.is_developer())', t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (private.can_write())', t || '_ins', t);
    execute format('create policy %I on public.%I for update to authenticated using (private.can_write()) with check (private.can_write())', t || '_upd', t);
    execute format('create policy %I on public.%I for delete to authenticated using (private.can_write())', t || '_del', t);
  end loop;
end $$;

-- Deleting registered phones: admin only.
drop policy if exists push_devices_dev on public.push_devices;
create policy push_devices_read on public.push_devices for select to authenticated using (private.is_developer());
create policy push_devices_ins on public.push_devices for insert to authenticated with check (private.is_developer());
create policy push_devices_upd on public.push_devices for update to authenticated using (private.is_developer()) with check (private.is_developer());
create policy push_devices_del on public.push_devices for delete to authenticated using (private.is_admin());
