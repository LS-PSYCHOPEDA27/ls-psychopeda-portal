import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const BASE = Deno.env.get("SUPABASE_URL") ?? "";
const PUBLIC = Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? Deno.env.get("SUPABASE_ANON_KEY") ?? "";
function serverKey(): string {
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (raw) {
    try {
      const parsed = JSON.parse(raw);
      const candidate = parsed.default ?? Object.values(parsed)[0];
      if (typeof candidate === "string" && candidate.length > 20) return candidate;
    } catch { /* fallback */ }
  }
  const legacy = Deno.env.get("SUPABASE_SECRET_KEY") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (legacy.length > 20) return legacy;
  throw new Error("SERVER_KEY_UNAVAILABLE");
}
const SERVICE = serverKey();
const ORIGINS = new Set(["https://ls-psychopeda27.github.io"]);
const cors = (origin: string) => origin && ORIGINS.has(origin) ? {
  "Access-Control-Allow-Origin": origin,
  "Access-Control-Allow-Headers": "Content-Type, Authorization, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin"
} : null;
const reply = (status: number, body: Record<string, unknown>, headers: HeadersInit = {}) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff", ...Object.fromEntries(new Headers(headers)) } });

async function authenticate(token: string) {
  if (!BASE.startsWith("https://") || !PUBLIC) throw new Error("PUBLIC_CONFIG_MISSING");
  const response = await fetch(`${BASE.replace(/\/$/, "")}/auth/v1/user`, {
    headers: { apikey: PUBLIC, Authorization: `Bearer ${token}` }
  });
  if (!response.ok) return null;
  return await response.json();
}
async function profileRole(userId: string) {
  const headers = new Headers({ apikey: SERVICE, "Content-Type": "application/json" });
  if (!SERVICE.startsWith("sb_secret_")) headers.set("Authorization", `Bearer ${SERVICE}`);
  const response = await fetch(`${BASE.replace(/\/$/, "")}/rest/v1/profiles?id=eq.${encodeURIComponent(userId)}&select=*&limit=1`, { headers });
  if (!response.ok) throw new Error("ADMIN_PROFILE_LOOKUP_FAILED");
  const profile = (await response.json())[0];
  if (profile?.role === "admin") return "admin";
  const roleHeaders = new Headers({ apikey: SERVICE, "Content-Type": "application/json" });
  if (!SERVICE.startsWith("sb_secret_")) roleHeaders.set("Authorization", `Bearer ${SERVICE}`);
  const roleCheck = await fetch(`${BASE.replace(/\/$/, "")}/rest/v1/rpc/has_finance_agent_access`, {
    method: "POST",
    headers: roleHeaders,
    body: JSON.stringify({ p_user_id: userId })
  });
  if (!roleCheck.ok) throw new Error("FINANCE_ROLE_LOOKUP_FAILED");
  if (await roleCheck.json() === true) return "finance_agent";
  return null;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin") ?? "";
  const headers = cors(origin);
  if (!headers) return new Response("Origine non autorisée.", { status: 403 });
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers });
  if (req.method !== "POST") return reply(405, { ok: false, error: "Méthode non autorisée." }, headers);
  try {
    const raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 4000) return reply(413, { ok: false, error: "Requête trop volumineuse." }, headers);
    let body: Record<string, unknown>;
    try { body = JSON.parse(raw || "{}"); } catch { return reply(400, { ok: false, error: "Données invalides." }, headers); }
    const token = req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return reply(401, { ok: false, error: "Session administrateur requise." }, headers);
    const user = await authenticate(token);
    if (!user?.id) return reply(401, { ok: false, error: "Session invalide." }, headers);
    const role = await profileRole(user.id);
    if (role !== "admin" && role !== "finance_agent") return reply(403, { ok: false, error: "Droits de validation financière requis." }, headers);

    const paymentId = String(body.payment_id ?? "");
    const decision = String(body.decision ?? "");
    const reason = typeof body.reason === "string" ? body.reason.trim().slice(0, 500) : "";
    const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    if (!uuid.test(paymentId) || !["confirmed", "rejected"].includes(decision)) return reply(400, { ok: false, error: "Identifiant ou décision invalide." }, headers);
    if (decision === "rejected" && reason.length < 3) return reply(400, { ok: false, error: "Un motif est obligatoire pour rejeter un paiement." }, headers);

    // Call the guarded SQL RPC with the server key after authenticating the human administrator above.
    // The service-only SQL routine validates p_admin_id against the finance-role registry and binds it to the audit.
    const rpcHeaders: Record<string, string> = { apikey: SERVICE, "Content-Type": "application/json" };
    if (!SERVICE.startsWith("sb_secret_")) rpcHeaders.Authorization = `Bearer ${SERVICE}`;
    const rpc = await fetch(`${BASE.replace(/\/$/, "")}/rest/v1/rpc/admin_verify_payment`, {
      method: "POST",
      headers: rpcHeaders,
      body: JSON.stringify({ p_payment_id: paymentId, p_decision: decision, p_reason: reason || null, p_admin_id: user.id })
    });
    const payload = await rpc.json().catch(() => ({}));
    if (!rpc.ok) {
      const message = String(payload?.message ?? payload?.details ?? "");
      if (message.includes("payment_already_decided")) return reply(409, { ok: false, error: "Ce paiement a déjà fait l’objet d’une décision." }, headers);
      if (message.includes("payment_not_found")) return reply(404, { ok: false, error: "Paiement introuvable." }, headers);
      if (rpc.status === 401 || rpc.status === 403) return reply(rpc.status, { ok: false, error: "Droits administrateur ou financiers requis." }, headers);
      console.error("admin-verify-payment RPC failed", rpc.status, message.slice(0, 300));
      return reply(503, { ok: false, error: "Validation administrative indisponible." }, headers);
    }
    return reply(200, {
      ok: true,
      payment_id: paymentId,
      status: decision,
      message: decision === "confirmed"
        ? "Paiement confirmé par la Direction. Le dossier et les droits sont mis à jour selon les règles applicables."
        : "Paiement rejeté. Le candidat doit consulter le motif communiqué par la Direction."
    }, headers);
  } catch (error) {
    console.error("admin-verify-payment", error instanceof Error ? error.message : "UNKNOWN");
    return reply(503, { ok: false, error: "Validation administrative indisponible." }, headers);
  }
});
