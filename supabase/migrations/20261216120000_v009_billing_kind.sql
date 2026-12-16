-- v009: how a shop pays (دفعة وحدة / اشتراك شهري / اشتراك سنوي); null = not set.
alter table public.billing add column if not exists kind text;
alter table public.billing drop constraint if exists billing_kind_check;
alter table public.billing add constraint billing_kind_check
  check (kind is null or kind in ('once','monthly','yearly'));
