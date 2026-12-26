# Edge functions on the hub server (gold-hub)

Copied from what is deployed live (checked 2026-12-14), so the repo matches the server.

| function | live version | what it does |
|---|---|---|
| `check-dev-access` | v4 | hourly developer-access check (cron `check-dev-access-hourly`) |
| `fetch-prices` | v4 | gold + USD/SYP every 15 min (cron `fetch-prices-15m`) into the `price_lab` schema; feeds `public.hub_prices` and the hub's «أسعار الدهب». Same code as Dar Dahab's `fetch-prices`, default schema `price_lab`. |
| `push` | v4 | Firebase notifications: shop triggers, the developer, and crash reports (v007) |
| `restore-shop` | not deployed | «نشّط» on a paused shop server: Management API restore |

Also live but retired (they only answer 410 "gone"), safe to delete from the Supabase dashboard:
`price-fetch-test` (v5), `fb-setup` (v2). They are not kept here.
