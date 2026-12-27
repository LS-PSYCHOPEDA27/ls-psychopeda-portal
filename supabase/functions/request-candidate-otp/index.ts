import "jsr:@supabase/functions-js/edge-runtime.d.ts";
const ORIGINS = new Set(["https://ls-psychopeda27.github.io","http://localhost:4173","http://127.0.0.1:4173"]);
Deno.serve((req: Request) => {
  const origin = req.headers.get("origin") ?? "";
  if (!ORIGINS.has(origin)) return new Response("Origine non autorisée.", { status: 403 });
  const headers = {
    "Content-Type":"application/json; charset=utf-8",
    "Cache-Control":"no-store",
    "X-Content-Type-Options":"nosniff",
    "Access-Control-Allow-Origin":origin,
    "Access-Control-Allow-Methods":"POST, OPTIONS",
    "Access-Control-Allow-Headers":"Content-Type, apikey, Authorization",
    "Vary":"Origin"
  };
  if (req.method === "OPTIONS") return new Response(null,{status:204,headers});
  if (req.method !== "POST") return new Response(JSON.stringify({ok:false,error:"Méthode non autorisée."}),{status:405,headers});
  return new Response(JSON.stringify({ok:false,code:"EMAIL_ONLY",error:"La vérification par SMS est abandonnée. Utilisez l’inscription et la confirmation par e-mail."}),{status:410,headers});
});