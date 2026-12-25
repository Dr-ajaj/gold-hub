-- v015: the three tables of v012_plans_and_reminders follow the same rule as
-- every other table: the team reads, an admin writes, and not while read-only
-- mode is on. (Support staff could write them.)
do $$
declare t text;
begin
  foreach t in array array['plans', 'shop_plans', 'shop_profiles'] loop
    execute format('drop policy if exists %I on public.%I', t || '_dev_all', t);
    execute format('create policy %I on public.%I for select to authenticated using (private.is_developer())', t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (private.can_write())', t || '_ins', t);
    execute format('create policy %I on public.%I for update to authenticated using (private.can_write()) with check (private.can_write())', t || '_upd', t);
    execute format('create policy %I on public.%I for delete to authenticated using (private.can_write())', t || '_del', t);
  end loop;
end $$;
