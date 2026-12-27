// check-dev-access (gold-hub): does the developer still reach each shop's
// Supabase project? Decision 2026-12-09: if a shop owner removes the developer
// from the shop's Supabase, the shop app goes read-only until it is restored.
//
// Callers: pg_cron hourly with header x-cron-secret (Vault 'access_cron_secret'),
// or the signed-in admin or an employee with «صحة السيرفرات», to check now.
// Token: Edge secret DEV_SUPABASE_PAT (developer's personal access token). It is
// only sent to api.supabase.com and never stored or returned.
//
// Control first: the hub's own project (CONTROL_REF, in the developer's own org,
// which the token must also cover). If the token can't read it, the token is the
// problem (expired / revoked / Supabase down) and NOTHING changes for any shop.
// With a working token, per shop:
//   200          -> ok: denials = 0, unlocked
//   401/403/404  -> denied: denials + 1, locked when denials >= 2
//   other        -> error: nothing changes
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";

const LOCK_AFTER = 2;
const CONTROL_REF = "izvrjdxmwscsieykrrgl"; // gold-hub itself
const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 1 });
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { "Content-Type": "application/json" } });

let _secret: string | null = null;
async function cronSecret(): Promise<string | null> {
  if (_secret) return _secret;
  const [r] = await sql`select decrypted_secret as s from vault.decrypted_secrets where name = 'access_cron_secret'`;
  return (_secret = r?.s ?? null);
}

/** The admin, or an employee with «صحة السيرفرات». */
async function mayCheck(req: Request): Promise<boolean> {
  const auth = req.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return false;
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
  });
  const { data, error } = await sb.rpc("hub_whoami");
  return !error && data?.developer === true && (data.admin === true || data.perms?.includes("care.servers") === true);
}

type Kind = "ok" | "denied" | "token_error" | "error";
async function probe(ref: string, pat: string): Promise<{ kind: Kind; http: number | null }> {
  try {
    const r = await fetch(`https://api.supabase.com/v1/projects/${ref}`, {
      headers: { Authorization: `Bearer ${pat}` },
      signal: AbortSignal.timeout(15000),
    });
    await r.body?.cancel();
    const kind: Kind = r.status === 200 ? "ok"
      : r.status === 401 || r.status === 403 || r.status === 404 ? "denied" : "error";
    return { kind, http: r.status };
  } catch (_) {
    return { kind: "error", http: null };
  }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const given = req.headers.get("x-cron-secret");
  const isCron = !!given && given === (await cronSecret());
  if (!isCron && !(await mayCheck(req))) return json({ error: "unauthorized" }, 401);

  const pat = Deno.env.get("DEV_SUPABASE_PAT") ?? "";
  if (!pat) return json({ error: "no_token" }, 503);

  const control = await probe(CONTROL_REF, pat);
  if (control.kind !== "ok") {
    await sql`update public.shop_access set status = 'token_error', last_http = ${control.http},
      last_checked_at = now(), updated_at = now() where enabled`;
    return json({ error: "token_error", http: control.http }, 503);
  }

  const shops = await sql`select shop_id, project_ref, denials, locked from public.shop_access where enabled`;
  const out: unknown[] = [];
  for (const s of shops) {
    const { kind, http } = await probe(s.project_ref, pat);
    let denials = s.denials as number, locked = s.locked as boolean;
    if (kind === "ok") { denials = 0; locked = false; }
    if (kind === "denied") { denials += 1; if (denials >= LOCK_AFTER) locked = true; }
    await sql`
      update public.shop_access set
        status = ${kind}, last_http = ${http}, last_checked_at = now(),
        last_ok_at = case when ${kind} = 'ok' then now() else last_ok_at end,
        denials = ${denials}, locked = ${locked},
        locked_since = case when ${locked} and not locked then now() when not ${locked} then null else locked_since end,
        updated_at = now()
      where shop_id = ${s.shop_id}`;
    if (locked !== s.locked) {
      await sql`insert into public.audit_log (actor_email, action, shop_id, detail)
        values ('system', ${locked ? "dev_access_locked" : "dev_access_unlocked"}, ${s.shop_id},
                ${sql.json({ http })})`;
    }
    out.push({ shop_id: s.shop_id, status: kind, http, denials, locked });
  }
  return json({ mode: isCron ? "cron" : "developer", shops: out });
});
