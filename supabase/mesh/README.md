# شبكة النداء الآلي · Heartbeat mesh

`mesh_ping.sql` — every gold server calls the others every 3 hours (staggered) so none hits Supabase's idle pause; 540 = paused.

| server | cron `mesh-ping` | peers (rpc) |
|---|---|---|
| hub (gold-hub) | `37 */3 * * *` | gold-saudi (mesh_ping), dar-dahab (screen_prices) |
| gold-saudi | `27 1-23/3 * * *` | hub (mesh_ping), dar-dahab (screen_prices) |
| Dar Dahab | `47 2-23/3 * * *` — not installed yet (server is under the shop's own account) | hub, gold-saudi (mesh_ping) |

Peer rows (with publishable keys) are inserted by hand on each server, never committed. Read with `select * from public.mesh_status();` (developer only).
