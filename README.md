# gold-hub — «قاعدة البيانات»

Developer hub above all shop apps (REFERENCE.md §15 in the private docs repo).

- Flutter (web, Android, iOS, Windows, macOS), Arabic RTL, dark theme.
- Server: own Supabase project `gold-hub` (eu-central-1). Schema in `supabase/migrations/`.
- Only e-mails in `public.developers` (with a confirmed e-mail) can sign in; everyone else is signed out.
- Control data only. Sales data stays on each shop's own server.

Heartbeat mesh between the servers: `supabase/mesh/` (applied by hand, not a migration).

Preview without a server: `flutter run -d chrome --dart-define=PREVIEW=login` (or `home`).
