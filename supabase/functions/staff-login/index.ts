// staff-login (gold-hub): a one-time sign-in code for an employee of the hub.
// Only the admin may ask, and only for someone already on the staff list
// (public.developers, not an admin). No mail is sent: the admin passes the
// code on, and the employee chooses a password with it («أول دخول»).
// Body: {email}. Answer: {code}. The code is never logged.
import { createClient } from "npm:@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...CORS },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  const auth = req.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return json({ error: "forbidden" }, 403);
  const url = Deno.env.get("SUPABASE_URL")!;

  const me = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: auth } } });
  const who = await me.rpc("hub_whoami");
  if (who.error || who.data?.admin !== true) return json({ error: "forbidden" }, 403);

  let email = "";
  try { email = String((await req.json())?.email ?? "").trim().toLowerCase(); } catch { /* below */ }
  if (!email || email.length > 160) return json({ error: "bad request" }, 400);

  const db = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { data: row, error } = await db.from("developers").select("email, role").eq("email", email).maybeSingle();
  if (error) return json({ error: "failed" }, 500);
  if (!row || row.role !== "support") return json({ error: "not staff" }, 404);

  // New person: an invite; someone who has signed in before: a recovery.
  let r = await db.auth.admin.generateLink({ type: "invite", email });
  if (r.error) r = await db.auth.admin.generateLink({ type: "recovery", email });
  const code = r.data?.properties?.email_otp;
  if (r.error || !code) return json({ error: "failed" }, 500);
  return json({ code });
});
