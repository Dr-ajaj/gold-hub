// push (gold-hub): sends notifications through Firebase Cloud Messaging (HTTP v1).
// Firebase project: gold-hub-cbbb5 (hub's Google account), decision 2026-12-11.
//
// Callers:
//  1. A shop's database trigger (header x-shop-secret; hub keeps only its sha256
//     in push_shop_keys). Body: {shop, kind, to: 'developer'|'shop', text, tokens}
//     to=developer -> private.push_targets (v023): the admin's phones, and those
//     of employees whose buttons show it; to=shop -> the tokens the shop sent.
//  2. The signed-in admin, or an employee with «تجربة إشعارات الموبايل»
//     (hub app, Authorization: Bearer <jwt>).
//     Body: {tokens?: string[], title, text, toDeveloper?: boolean}
//     toDeveloper = the caller's own phones.
//  3. The hub database itself (x-cron-secret), e.g. a new crash kind (v007).
// Secret: Edge secret FIREBASE_SA = the service-account JSON (never returned/logged).
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 1 });
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info, x-shop-secret",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { "Content-Type": "application/json", ...CORS } });

async function sha256(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** The caller's e-mail when they may send ('' = an admin), else null. */
async function sender(req: Request): Promise<string | null> {
  const auth = req.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return null;
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
  });
  const { data, error } = await sb.rpc("hub_whoami");
  if (error || data?.developer !== true) return null;
  if (data.admin === true) return "";
  if (data.read_only === true || !data.perms?.includes("care.push")) return null;
  const { data: u } = await sb.auth.getUser(auth.slice(7));
  return u.user?.email?.toLowerCase() ?? null;
}

type Target = { token: string; mine: boolean };
const targets = async (kind: string, shop: string | null) =>
  (await sql`select token, mine from private.push_targets(${kind}, ${shop})`) as unknown as Target[];

// ---- Google OAuth token from the service account (cached ~50 min) ----
let _tok: { v: string; exp: number } | null = null;
const b64u = (b: ArrayBuffer | Uint8Array | string) => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : new Uint8Array(b as ArrayBuffer);
  let s = "";
  for (const x of bytes) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
function sa(): { client_email: string; private_key: string; project_id: string } {
  const raw = Deno.env.get("FIREBASE_SA");
  if (!raw) throw new Error("FIREBASE_SA missing");
  return JSON.parse(raw);
}
async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (_tok && _tok.exp > now + 60) return _tok.v;
  const { client_email, private_key } = sa();
  const head = b64u(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64u(JSON.stringify({
    iss: client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600,
  }));
  const pem = private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claim}`));
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    signal: AbortSignal.timeout(10000),
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${head}.${claim}.${b64u(sig)}`,
    }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("google token failed");
  _tok = { v: j.access_token, exp: now + 3000 };
  return _tok.v;
}

/** FCM's own word for a refusal: UNREGISTERED, SENDER_ID_MISMATCH, … */
function fcmCode(status: number, body: string): string {
  try {
    const e = JSON.parse(body).error ?? {};
    const d = (e.details ?? []).find((x: Record<string, unknown>) => typeof x.errorCode === "string");
    return String(d?.errorCode ?? e.status ?? `HTTP_${status}`).slice(0, 40);
  } catch {
    return `HTTP_${status}`;
  }
}
/** «UNREGISTERED×19, TIMEOUT×1» for push_log.error; null = nothing failed. */
const summary = (codes: Record<string, number>): string | null =>
  Object.entries(codes).sort((a, b) => b[1] - a[1]).map(([c, n]) => `${c}×${n}`).join(", ").slice(0, 200) || null;

/** Sends to each token; returns counts, the tokens that will never work again
 *  (the app is gone from that phone, or the token belongs to another Firebase
 *  project) and how many failed for each reason.
 *  [data] goes with the ring (strings only), so a tap opens the right place
 *  in the hub (2026-12-30: open / shop / shop_uuid / member). */
async function send(tokens: string[], title: string, body: string, link?: string, data?: Record<string, string>) {
  const t = await accessToken();
  const pid = sa().project_id;
  let sent = 0, failed = 0;
  const dead: string[] = [];
  const codes: Record<string, number> = {};
  const fail = (code: string) => { failed++; codes[code] = (codes[code] ?? 0) + 1; };
  await Promise.all([...new Set(tokens)].slice(0, 500).map(async (token) => {
    // One phone that does not answer in time counts as failed; the rest go on.
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${pid}/messages:send`, {
      method: "POST",
      signal: AbortSignal.timeout(10000),
      headers: { Authorization: `Bearer ${t}`, "Content-Type": "application/json" },
      body: JSON.stringify({ message: {
        token,
        notification: { title, body },
        data: data && Object.keys(data).length ? data : undefined,
        webpush: { fcm_options: link ? { link } : undefined, notification: { dir: "rtl", lang: "ar" } },
        android: { priority: "high" },
      } }),
    }).catch(() => null);
    if (!r) fail("TIMEOUT");
    else if (r.ok) sent++;
    else {
      const code = fcmCode(r.status, await r.text().catch(() => ""));
      fail(code);
      if (r.status === 404 || code === "UNREGISTERED" || code === "SENDER_ID_MISMATCH") dead.push(token);
    }
  }));
  return { sent, failed, dead, codes };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  let b: Record<string, unknown>;
  try { b = await req.json(); } catch { return json({ error: "bad json" }, 400); }
  const clip = (v: unknown, n: number) => String(v ?? "").slice(0, n);

  try {
    // 3. The hub's own database (report_crashes, v007): header x-cron-secret
    //    (Vault 'access_cron_secret'). Always to the developer.
    const cronSecret = req.headers.get("x-cron-secret");
    if (cronSecret) {
      const [s] = await sql`select decrypted_secret as s from vault.decrypted_secrets where name = 'access_cron_secret'`;
      if (!s || s.s !== cronSecret) return json({ error: "forbidden" }, 403);
      const tokens = (await targets("hub", null)).map((r) => r.token);
      const r = await send(tokens, clip(b.title, 80) || "عطل جديد", clip(b.text, 180));
      if (r.dead.length) await sql`delete from public.push_devices where token = any(${r.dead})`;
      await sql`insert into public.push_log (shop_id, direction, sent, failed, error)
        values (${clip(b.shop, 64) || null}, ${"crash_push"}, ${r.sent}, ${r.failed}, ${summary(r.codes)})`;
      return json({ sent: r.sent, failed: r.failed });
    }

    const shopSecret = req.headers.get("x-shop-secret");
    if (shopSecret) {
      const shop = clip(b.shop, 64);
      const [k] = await sql`select k.secret_hash, s.name from public.push_shop_keys k
        join public.shops s on s.id = k.shop_id where k.shop_id = ${shop}`;
      if (!k || k.secret_hash !== await sha256(shopSecret)) return json({ error: "forbidden" }, 403);
      const toDev = b.to === "developer";
      const to = toDev ? await targets(b.kind === "device" ? "device" : "support", shop) : [];
      const tokens = toDev ? to.filter((x) => x.mine).map((x) => x.token)
        : (Array.isArray(b.tokens) ? b.tokens.map((x) => clip(x, 4096)) : []);
      // kind 'notify' = the shop's developer panel sent a message/theme/update
      // with «إشعار للموبايل» on: it carries its own title.
      // kind 'device' = a device signed in to the shop for the first time.
      const title = toDev
        ? (b.kind === "device" ? `جهاز جديد · ${k.name}` : `رسالة دعم · ${k.name}`)
        : b.kind === "notify" ? (clip(b.title, 80) || String(k.name)) : "ردّ من الدعم";
      // What a tap opens (shop v202 sends open / shop_uuid / member).
      const data: Record<string, string> = {};
      for (const [k, v] of [["kind", b.kind], ["open", b.open], ["shop_uuid", b.shop_uuid], ["member", b.member]] as const) {
        if (v !== undefined && v !== null && String(v) !== "") data[k] = clip(v, 64);
      }
      data.shop = shop;
      const finalTitle = !toDev && b.kind === "support" && b.title ? clip(b.title, 80) : title;
      const r = await send(tokens, finalTitle, clip(b.text, 180), undefined, data);
      // An employee's phone only hears that something came, not its words.
      const staff = to.filter((x) => !x.mine).map((x) => x.token);
      if (staff.length) {
        const s = await send(staff, title, b.kind === "device" ? "ينتظر الموافقة" : "وصلت رسالة جديدة", undefined, data);
        r.sent += s.sent, r.failed += s.failed, r.dead.push(...s.dead);
        for (const [c, n] of Object.entries(s.codes)) r.codes[c] = (r.codes[c] ?? 0) + n;
      }
      if (toDev && r.dead.length) await sql`delete from public.push_devices where token = any(${r.dead})`;
      await sql`insert into public.push_log (shop_id, direction, sent, failed, error)
        values (${shop}, ${toDev ? "to_developer" : "to_shop"}, ${r.sent}, ${r.failed}, ${summary(r.codes)})`;
      // The shop's own dead tokens go back to it: its server deletes them. The
      // hub's phones are never named to a shop.
      return json({ sent: r.sent, failed: r.failed, dead: toDev ? [] : r.dead });
    }

    const who = await sender(req);
    if (who === null) return json({ error: "forbidden" }, 403);
    const tokens = b.toDeveloper === true
      ? who === ""
        ? (await targets("hub", null)).map((r) => r.token)
        : (await sql`select token from public.push_devices where email = ${who}`).map((r) => r.token as string)
      : (Array.isArray(b.tokens) ? b.tokens.map((x) => clip(x, 4096)) : []);
    const r = await send(tokens, clip(b.title, 80) || "قاعدة البيانات", clip(b.text, 300));
    if (b.toDeveloper === true && r.dead.length) await sql`delete from public.push_devices where token = any(${r.dead})`;
    await sql`insert into public.push_log (shop_id, direction, sent, failed, error)
      values (${clip(b.shop, 64) || null}, ${b.toDeveloper === true ? "test" : "broadcast"}, ${r.sent}, ${r.failed}, ${summary(r.codes)})`;
    return json({ sent: r.sent, failed: r.failed });
  } catch (e) {
    const msg = e instanceof Error ? e.message : "error";
    try { await sql`insert into public.push_log (direction, error) values ('error', ${msg.slice(0, 200)})`; } catch { /* ignore */ }
    return json({ error: msg === "FIREBASE_SA missing" ? "not configured" : "send failed" }, 500);
  }
});
