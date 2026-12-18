import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const BASE = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/$/, "");
function readKey(jsonName: string, ...legacyNames: string[]): string {
  const raw = Deno.env.get(jsonName);
  if (raw) {
    try {
      const parsed = JSON.parse(raw);
      const candidate = parsed.default ?? Object.values(parsed)[0];
      if (typeof candidate === "string" && candidate.length > 20) return candidate;
    } catch { /* try legacy key names */ }
  }
  for (const name of legacyNames) {
    const value = Deno.env.get(name) ?? "";
    if (value.length > 20) return value;
  }
  return "";
}
const SERVICE = readKey("SUPABASE_SECRET_KEYS", "SUPABASE_SECRET_KEY", "SUPABASE_SERVICE_ROLE_KEY");
const PUBLIC = readKey("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_PUBLISHABLE_KEY", "SUPABASE_ANON_KEY");
const ORIGINS = new Set([
  "https://ls-psychopeda27.github.io",
  "http://localhost:4173",
  "http://127.0.0.1:4173",
]);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function headers(origin: string) {
  return {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Access-Control-Allow-Origin": origin,
    "Access-Control-Allow-Methods": "GET, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, Authorization, apikey",
    "Vary": "Origin",
  };
}
function reply(status: number, body: Record<string, unknown>, h: HeadersInit) {
  return new Response(JSON.stringify(body), { status, headers: h });
}
function serviceHeaders() {
  const h = new Headers({ apikey: SERVICE, "Content-Type": "application/json" });
  if (!SERVICE.startsWith("sb_secret_")) h.set("Authorization", `Bearer ${SERVICE}`);
  return h;
}
async function db(path: string) {
  if (!BASE.startsWith("https://") || !SERVICE || !PUBLIC) throw new Error("SERVER_CONFIG_MISSING");
  return fetch(`${BASE}/rest/v1/${path}`, { headers: serviceHeaders() });
}
async function fetchRows(path: string): Promise<Record<string, unknown>[]> {
  const response = await db(path);
  if (!response.ok) throw new Error("PAYMENT_RELATED_LOOKUP_FAILED");
  const value = await response.json();
  if (!Array.isArray(value)) throw new Error("INVALID_DATABASE_RESPONSE");
  return value;
}
function inFilter(ids: string[]) {
  return `in.(${ids.filter((id) => UUID.test(id)).join(",")})`;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin") ?? "";
  if (!ORIGINS.has(origin)) return new Response("Origine non autorisée.", { status: 403 });
  const h = headers(origin);
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: h });
  if (req.method !== "GET") return reply(405, { ok: false, error: "Méthode non autorisée." }, h);

  try {
    if (!BASE.startsWith("https://") || !SERVICE || !PUBLIC) throw new Error("SERVER_CONFIG_MISSING");
    const token = req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return reply(401, { ok: false, error: "Session administrateur requise." }, h);

    const who = await fetch(`${BASE}/auth/v1/user`, {
      headers: { apikey: PUBLIC, Authorization: `Bearer ${token}` },
    });
    if (!who.ok) return reply(401, { ok: false, error: "Session invalide ou expirée." }, h);
    const user = await who.json();
    if (typeof user?.id !== "string" || !UUID.test(user.id)) {
      return reply(401, { ok: false, error: "Utilisateur non authentifié." }, h);
    }

    const roleRows = await fetchRows(
      `profiles?id=eq.${encodeURIComponent(user.id)}&select=role&limit=1`,
    );
    const role = roleRows[0]?.role;
    if (role !== "admin" && role !== "finance_agent") {
      return reply(403, { ok: false, error: "Droits administrateur ou financiers requis." }, h);
    }

    const payments = await fetchRows(
      "payments?select=id,user_id,amount,method,reference,payment_type,service_label,candidate_name,candidate_phone,proof_path,created_at,inscription_id,diagnostic_request_id,service_request_id&status=eq.pending&order=created_at.desc&limit=500",
    );
    const userIds = [...new Set(payments.map((p) => String(p.user_id ?? "")).filter((id) => UUID.test(id)))];
    const inscriptionIds = [...new Set(payments.map((p) => String(p.inscription_id ?? "")).filter((id) => UUID.test(id)))];
    const diagnosticIds = [...new Set(payments.map((p) => String(p.diagnostic_request_id ?? "")).filter((id) => UUID.test(id)))];

    const [profiles, inscriptions, diagnostics] = await Promise.all([
      userIds.length ? fetchRows(`profiles?select=id,display_name,phone&id=${inFilter(userIds)}`) : Promise.resolve([]),
      inscriptionIds.length ? fetchRows(`inscriptions?select=id,formation,status&id=${inFilter(inscriptionIds)}`) : Promise.resolve([]),
      diagnosticIds.length ? fetchRows(`diagnostic_requests?select=id,reference,target_exam,priority,details&id=${inFilter(diagnosticIds)}`) : Promise.resolve([]),
    ]);

    const profileById = new Map(profiles.map((row) => [String(row.id), row]));
    const inscriptionById = new Map(inscriptions.map((row) => [String(row.id), row]));
    const diagnosticById = new Map(diagnostics.map((row) => [String(row.id), row]));

    const result = payments.map((payment) => {
      const profile = profileById.get(String(payment.user_id ?? ""));
      const inscription = inscriptionById.get(String(payment.inscription_id ?? ""));
      const diagnostic = diagnosticById.get(String(payment.diagnostic_request_id ?? ""));
      return {
        id: payment.id,
        candidate_name: payment.candidate_name || profile?.display_name || "Candidat",
        candidate_phone: payment.candidate_phone || profile?.phone || null,
        amount: payment.amount,
        service_label: payment.service_label || payment.payment_type || "Paiement",
        payment_type: payment.payment_type,
        method: payment.method,
        reference: payment.reference,
        submitted_at: payment.created_at,
        proof_path: payment.proof_path,
        formation: inscription?.formation ?? null,
        inscription_status: inscription?.status ?? null,
        diagnostic_request: diagnostic ? {
          reference: diagnostic.reference,
          target_exam: diagnostic.target_exam,
          priority: diagnostic.priority,
          details: diagnostic.details,
        } : null,
      };
    });

    return reply(200, { ok: true, payments: result }, h);
  } catch (error) {
    console.error("admin-list-payments", error instanceof Error ? error.message : "UNKNOWN");
    return reply(503, { ok: false, error: "Liste des paiements indisponible pour le moment." }, h);
  }
});
