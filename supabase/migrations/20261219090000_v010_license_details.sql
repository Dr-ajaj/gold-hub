-- v010: «الترخيص والدفع» details (طلب د. محمد 2026-12-19).
-- Owner name / phone / shop info on the shop's billing row, and where a
-- payment was paid. Hub only; nothing on the shops' servers.
alter table public.billing add column if not exists owner_name text;
alter table public.billing add column if not exists owner_phone text;
alter table public.billing add column if not exists shop_info text;
alter table public.billing drop constraint if exists billing_owner_len;
alter table public.billing add constraint billing_owner_len check (
  coalesce(length(owner_name), 0) <= 120
  and coalesce(length(owner_phone), 0) <= 40
  and coalesce(length(shop_info), 0) <= 1000
);
alter table public.payments add column if not exists paid_via text
  check (paid_via is null or length(paid_via) <= 120);
