-- v017: «عقود المحلات» fill themselves. A shop with a package (or added with
-- the new-shop form) follows its way of paying: «دائم» has no end date,
-- monthly ends on the next payment date. Notes and the signed file stay by hand.
alter table public.contracts add column if not exists auto boolean not null default false;
alter table public.contracts add column if not exists file_path text;
alter table public.contracts add column if not exists file_name text check (length(file_name) <= 200);

create or replace function private.sync_contract(p_shop text) returns void
language plpgsql security definer set search_path = '' as $$
declare b record;
begin
  select kind, next_due into b from public.billing where shop_id = p_shop;
  if b.kind is null or b.kind not in ('once', 'monthly') then return; end if;
  if not exists (select 1 from public.shop_plans where shop_id = p_shop)
     and not exists (select 1 from public.contracts where shop_id = p_shop and auto) then
    return;
  end if;
  insert into public.contracts as c (shop_id, starts_on, ends_on, permanent, remind_days, auto)
  values (p_shop, (now() at time zone 'Asia/Riyadh')::date,
          case when b.kind = 'monthly' then b.next_due end, b.kind = 'once', 7, true)
  on conflict (shop_id) do update set
    starts_on = coalesce(c.starts_on, excluded.starts_on),
    ends_on = excluded.ends_on,
    permanent = excluded.permanent,
    auto = true,
    updated_at = now();
end $$;

create or replace function private.sync_contract_row() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.sync_contract(new.shop_id);
  return null;
end $$;
revoke all on function private.sync_contract(text), private.sync_contract_row() from public;

drop trigger if exists billing_contract on public.billing;
create trigger billing_contract after insert or update of kind, next_due on public.billing
  for each row execute function private.sync_contract_row();
drop trigger if exists shop_plans_contract on public.shop_plans;
create trigger shop_plans_contract after insert or update on public.shop_plans
  for each row execute function private.sync_contract_row();

select private.sync_contract(shop_id) from public.shop_plans;

-- The signed contract file: a private bucket, the team reads, an admin writes.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('contracts', 'contracts', false, 10485760,
        array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do nothing;
create policy contract_files_read on storage.objects for select to authenticated
  using (bucket_id = 'contracts' and private.is_developer());
create policy contract_files_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'contracts' and private.can_write());
create policy contract_files_del on storage.objects for delete to authenticated
  using (bucket_id = 'contracts' and private.can_write());
