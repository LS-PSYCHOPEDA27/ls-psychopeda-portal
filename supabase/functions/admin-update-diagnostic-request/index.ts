import "jsr:@supabase/functions-js/edge-runtime.d.ts";
const BASE=(Deno.env.get("SUPABASE_URL")??"").replace(/\/$/,"");
function key(jsonName:string,...legacy:string[]):string{const raw=Deno.env.get(jsonName);if(raw){try{const v=JSON.parse(raw);const k=v.default??Object.values(v)[0];if(typeof k==="string"&&k.length>20)return k;}catch{}}for(const n of legacy){const k=Deno.env.get(n)??"";if(k.length>20)return k;}return "";}
const SERVICE=key("SUPABASE_SECRET_KEYS","SUPABASE_SECRET_KEY","SUPABASE_SERVICE_ROLE_KEY");
const PUBLIC=key("SUPABASE_PUBLISHABLE_KEYS","SUPABASE_PUBLISHABLE_KEY","SUPABASE_ANON_KEY");
const ORIGINS=new Set(["https://ls-psychopeda27.github.io","http://localhost:4173","http://127.0.0.1:4173"]);
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
function cors(o:string){return {"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff","Access-Control-Allow-Origin":o,"Access-Control-Allow-Methods":"GET, POST, OPTIONS","Access-Control-Allow-Headers":"Content-Type, Authorization, apikey","Vary":"Origin"};}
function out(s:number,b:Record<string,unknown>,h:HeadersInit){return new Response(JSON.stringify(b),{status:s,headers:h});}
function dbHeaders(){const h=new Headers({apikey:SERVICE,"Content-Type":"application/json"});if(!SERVICE.startsWith("sb_secret_"))h.set("Authorization",`Bearer ${SERVICE}`);return h;}
async function db(path:string,init:RequestInit={}){if(!BASE.startsWith("https://")||!SERVICE||!PUBLIC)throw new Error("SERVER_CONFIG_MISSING");const h=new Headers(init.headers);h.set("apikey",SERVICE);h.set("Content-Type","application/json");if(!SERVICE.startsWith("sb_secret_"))h.set("Authorization",`Bearer ${SERVICE}`);return fetch(`${BASE}/rest/v1/${path}`,{...init,headers:h});}
async function admin(req:Request){const token=req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];if(!token)return {ok:false as const,status:401,error:"Session administrateur requise."};const who=await fetch(`${BASE}/auth/v1/user`,{headers:{apikey:PUBLIC,Authorization:`Bearer ${token}`}});if(!who.ok)return {ok:false as const,status:401,error:"Session invalide."};const user=await who.json();if(typeof user?.id!=="string"||!UUID.test(user.id))return {ok:false as const,status:401,error:"Utilisateur non authentifié."};const p=await fetch(`${BASE}/rest/v1/profiles?id=eq.${encodeURIComponent(user.id)}&select=role&limit=1`,{headers:dbHeaders()});if(!p.ok)throw new Error("ADMIN_ROLE_LOOKUP_FAILED");if((await p.json())[0]?.role!=="admin")return {ok:false as const,status:403,error:"Droits administrateur requis."};return {ok:true as const,user};}

const clean=(v:unknown,max:number)=>String(v??"").trim().replace(/[\u0000-\u001f\u007f]/g,"").slice(0,max);
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin")??"";if(!ORIGINS.has(origin))return new Response("Origine non autorisée.",{status:403});const h=cors(origin);
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:h});if(req.method!=="POST")return out(405,{ok:false,error:"Méthode non autorisée."},h);
 try{
  const a=await admin(req);if(!a.ok)return out(a.status,{ok:false,error:a.error},h);
  const raw=await req.text();if(new TextEncoder().encode(raw).byteLength>5000)return out(413,{ok:false,error:"Données trop volumineuses."},h);
  let b:Record<string,unknown>;try{b=JSON.parse(raw||"{}");}catch{return out(400,{ok:false,error:"Données invalides."},h);}
  const id=String(b.diagnostic_request_id??""),status=String(b.request_status??""),note=clean(b.admin_note,1000),deliverable=clean(b.deliverable_note,2000);
  if(!UUID.test(id)||!["received","in_review","completed","cancelled"].includes(status))return out(400,{ok:false,error:"Identifiant ou statut invalide."},h);
  const r=await db(`diagnostic_requests?id=eq.${encodeURIComponent(id)}&select=id,request_status,payment_status&limit=1`);if(!r.ok)throw new Error("DIAGNOSTIC_LOOKUP_FAILED");
  const old=(await r.json())[0];if(!old)return out(404,{ok:false,error:"Demande d’Auscultation introuvable."},h);
  if(["completed","cancelled"].includes(String(old.request_status))&&status!==old.request_status)return out(409,{ok:false,error:"Cette demande est déjà clôturée."},h);
  if(status==="completed"&&old.payment_status!=="confirmed")return out(409,{ok:false,error:"Le paiement de l’Auscultation doit être confirmé avant la clôture."},h);
  if(status==="completed"&&deliverable.length<5)return out(400,{ok:false,error:"Décrivez le livrable effectivement remis au candidat (5 caractères minimum)."},h);
  const patch:Record<string,unknown>={request_status:status,admin_note:note||null};
  if(status==="completed"){patch.deliverable_status="delivered";patch.deliverable_note=deliverable;patch.delivered_at=new Date().toISOString();patch.delivered_by=a.user.id;}
  if(status==="cancelled"||status==="in_review"||status==="received"){patch.updated_at=new Date().toISOString();}
  const changed=await db(`diagnostic_requests?id=eq.${encodeURIComponent(id)}`,{method:"PATCH",headers:{"Prefer":"return=representation"},body:JSON.stringify(patch)});
  if(!changed.ok){const detail=await changed.text();console.error("admin-update-diagnostic-request database error",changed.status,detail.slice(0,250));throw new Error("DIAGNOSTIC_UPDATE_FAILED");}
  const rows=await changed.json();if(!Array.isArray(rows)||!rows[0]?.id)return out(409,{ok:false,error:"Mise à jour non confirmée."},h);
  return out(200,{ok:true,request:rows[0]},h);
 }catch(e){console.error("admin-update-diagnostic-request",e instanceof Error?e.message:"UNKNOWN");return out(503,{ok:false,error:"Mise à jour de la demande indisponible."},h);}
});
