-- v008: a contract can be permanent (paid once, no end date).
alter table public.contracts add column if not exists permanent boolean not null default false;
alter table public.contracts drop constraint if exists contracts_permanent_no_end;
alter table public.contracts add constraint contracts_permanent_no_end
  check (not permanent or ends_on is null);
