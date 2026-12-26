// restore-shop (gold-hub): the «نشّط» button for a paused shop server.
// Calls the Supabase Management API restore with the developer's token (edge
// secret DEV_SUPABASE_PAT, which then needs write access to projects). Supabase
// allows restore to Owner / Administrator of the shop's organization only, so a
// Developer role gets 403. Developer of the hub only.
import { createClient } from "npm:@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...CORS, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("authorization") ?? "" } },
  });
  const who = await sb.rpc("hub_whoami");
  if (who.error || who.data?.developer !== true) return json({ error: "unauthorized" }, 401);

  const pat = Deno.env.get("DEV_SUPABASE_PAT") ?? "";
  if (!pat) return json({ error: "no_token" }, 503);

  // The project comes from the shop's own row, never from the caller.
  const { shop_id } = await req.json().catch(() => ({}));
  const { data: shop } = await sb.from("shops").select("server_url").eq("id", shop_id ?? "").maybeSingle();
  const ref = /^https:\/\/([a-z0-9]{20})\.supabase\.co/.exec(shop?.server_url ?? "")?.[1];
  if (!ref) return json({ error: "no_project" }, 400);

  const r = await fetch(`https://api.supabase.com/v1/projects/${ref}/restore`, {
    method: "POST",
    headers: { Authorization: `Bearer ${pat}` },
    signal: AbortSignal.timeout(30000),
  });
  await r.body?.cancel();
  if (r.status >= 300) return json({ error: "restore", http: r.status }, 502);
  await sb.from("audit_log").insert({ action: "server_restore", shop_id, detail: {} });
  return json({ ok: true });
});
