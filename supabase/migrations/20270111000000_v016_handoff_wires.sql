-- v016: «ملف تسليم محل» grows from 8 to 22 wires (REFERENCE §58). Only the
-- allowed wire names widen; no row changes. Hub only.
alter table public.shop_handoff drop constraint shop_handoff_wire_check;
alter table public.shop_handoff add constraint shop_handoff_wire_check check (wire in (
  'folder', 'server', 'server_version', 'dev_email', 'email_sender', 'second_code',
  'owner', 'profile', 'plan', 'contract', 'features', 'pieces',
  'site', 'android_key', 'first_release', 'firebase', 'devices',
  'trial_data', 'backup', 'ownership', 'dev_access', 'lock_test'
));
