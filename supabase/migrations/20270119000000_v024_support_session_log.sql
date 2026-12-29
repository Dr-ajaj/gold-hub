-- v024 «رسائل الدعم» as a session (shop v201, 2026-12-29): when the developer
-- ends a chat, the conversation is deleted on the shop's server and the hub
-- keeps its one line (v019) with how long it lasted. Safe to run twice.
alter table public.support_closed
  add column if not exists seconds int check (seconds is null or seconds >= 0);
notify pgrst, 'reload schema';
