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
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:h});if(req.method!=="GET")return out(405,{ok:false,error:"Méthode non autorisée."},h);
 try{const a=await admin(req);if(!a.ok)return out(a.status,{ok:false,error:a.error},h);
  const r=await db("inscriptions?select=id,user_id,formation,status,created_at,admin_note,tuition_due,registration_fee,approved_at&order=created_at.desc&limit=500");if(!r.ok)throw new Error("INSCRIPTION_LIST_FAILED");
  const rows=await r.json();if(!Array.isArray(rows))throw new Error("INVALID_DATABASE_RESPONSE");
  const ids=[...new Set(rows.map((x)=>String(x.user_id??"")).filter((x)=>UUID.test(x)))];
  let profiles:Record<string,unknown>[]=[];
  if(ids.length){const p=await db(`profiles?select=id,display_name,phone&id=in.(${ids.join(",")})`);if(!p.ok)throw new Error("CANDIDATE_PROFILE_LOOKUP_FAILED");profiles=await p.json();if(!Array.isArray(profiles))throw new Error("INVALID_PROFILE_RESPONSE");}
  const byId=new Map(profiles.map((p)=>[String(p.id),p]));
  const inscriptions=rows.map((row)=>{const profile=byId.get(String(row.user_id??""));return {...row,candidate_name:profile?.display_name||"Candidat",candidate_phone:profile?.phone??null};});
  return out(200,{ok:true,inscriptions},h);
 }catch(e){console.error("admin-list-inscriptions",e instanceof Error?e.message:"UNKNOWN");return out(503,{ok:false,error:"Liste des inscriptions indisponible."},h);}
});
