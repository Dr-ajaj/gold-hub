-- v011: once a hub account turns on the second sign-in code (TOTP), its
-- password alone opens nothing. No change until a code is turned on.

-- True when this session passed the second code, or the account has none.
create or replace function private.second_code_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select auth.jwt()) ->> 'aal', 'aal1') = 'aal2'
    or not exists (select 1 from auth.mfa_factors f
                   where f.user_id = (select auth.uid()) and f.status::text = 'verified');
$$;
revoke all on function private.second_code_ok() from public;
grant execute on function private.second_code_ok() to authenticated;

create or replace function private.is_developer() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.developers d
    join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and u.email_confirmed_at is not null
  ) and private.second_code_ok();
$$;

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.developers d
    join auth.users u on lower(u.email) = d.email
    where u.id = auth.uid() and u.email_confirmed_at is not null and d.role = 'admin'
  ) and private.second_code_ok();
$$;
