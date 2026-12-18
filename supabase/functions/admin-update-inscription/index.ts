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

Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin")??"";if(!ORIGINS.has(origin))return new Response("Origine non autorisée.",{status:403});const h=cors(origin);
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:h});if(req.method!=="POST")return out(405,{ok:false,error:"Méthode non autorisée."},h);
 try{
  const a=await admin(req);if(!a.ok)return out(a.status,{ok:false,error:a.error},h);
  const raw=await req.text();if(new TextEncoder().encode(raw).byteLength>4000)return out(413,{ok:false,error:"Requête trop volumineuse."},h);
  let b:Record<string,unknown>;try{b=JSON.parse(raw||"{}");}catch{return out(400,{ok:false,error:"Données invalides."},h);}
  const id=String(b.inscription_id??""),status=String(b.status??""),note=String(b.note??"").trim().slice(0,1000);
  if(!UUID.test(id)||!["approved","rejected"].includes(status))return out(400,{ok:false,error:"Identifiant ou décision invalide."},h);
  const tuition=Number(b.tuition_due),fee=Number(b.registration_fee);
  if(status==="approved"&&(!Number.isSafeInteger(tuition)||tuition<=0||tuition>10000000||!Number.isSafeInteger(fee)||fee<0||fee>1000000))return out(400,{ok:false,error:"Montants de scolarité ou d’inscription invalides."},h);
  const current=await db(`inscriptions?id=eq.${encodeURIComponent(id)}&select=id,status,user_id&limit=1`);if(!current.ok)throw new Error("INSCRIPTION_LOOKUP_FAILED");
  const found=(await current.json())[0];if(!found)return out(404,{ok:false,error:"Inscription introuvable."},h);
  const patch:Record<string,unknown>={status,admin_note:note||null,updated_at:new Date().toISOString(),approved_by:status==="approved"?a.user.id:null,approved_at:status==="approved"?new Date().toISOString():null};
  if(status==="approved"){patch.tuition_due=tuition;patch.registration_fee=fee;}
  const changed=await db(`inscriptions?id=eq.${encodeURIComponent(id)}`,{method:"PATCH",headers:{"Prefer":"return=representation"},body:JSON.stringify(patch)});
  if(!changed.ok){const detail=await changed.text();console.error("admin-update-inscription database error",changed.status,detail.slice(0,300));throw new Error("INSCRIPTION_UPDATE_FAILED");}
  const rows=await changed.json();if(!Array.isArray(rows)||!rows[0]?.id)return out(409,{ok:false,error:"La mise à jour n’a pas été confirmée."},h);
  return out(200,{ok:true,inscription:rows[0],message:status==="approved"?"Inscription approuvée. Les droits pédagogiques restent soumis aux paiements confirmés.":"Inscription rejetée."},h);
 }catch(e){console.error("admin-update-inscription",e instanceof Error?e.message:"UNKNOWN");return out(503,{ok:false,error:"Mise à jour de l’inscription indisponible."},h);}
});
