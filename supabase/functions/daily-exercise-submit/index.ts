import "jsr:@supabase/functions-js/edge-runtime.d.ts";
const BASE=Deno.env.get("SUPABASE_URL")??"";
function parseKey(raw:string|undefined):string{if(!raw)return "";try{const p=JSON.parse(raw);const v=p.default??Object.values(p)[0];return typeof v==="string"?v:""}catch{return ""}}
const SERVICE=parseKey(Deno.env.get("SUPABASE_SECRET_KEYS"))||Deno.env.get("SUPABASE_SECRET_KEY")||Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")||"";
const PUBLIC=parseKey(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS"))||Deno.env.get("SUPABASE_PUBLISHABLE_KEY")||Deno.env.get("SUPABASE_ANON_KEY")||"";
const ORIGINS=new Set(["https://ls-psychopeda27.github.io"]);
function cors(o:string){if(!ORIGINS.has(o))return null;return {"Access-Control-Allow-Origin":o,"Access-Control-Allow-Headers":"Content-Type, Authorization, apikey, x-ls-visitor-token","Access-Control-Allow-Methods":"GET, POST, OPTIONS","Vary":"Origin"};}
function reply(s:number,b:Record<string,unknown>,h:Record<string,string>){return new Response(JSON.stringify(b),{status:s,headers:{"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff",...h}});}
async function db(path:string,init:RequestInit={}){if(!BASE.startsWith("https://")||!SERVICE)throw new Error("SERVER_CONFIG_MISSING");const h=new Headers(init.headers);h.set("apikey",SERVICE);h.set("Content-Type","application/json");if(!SERVICE.startsWith("sb_secret_"))h.set("Authorization",`Bearer ${SERVICE}`);return fetch(`${BASE.replace(/\/$/,"")}/rest/v1/${path}`,{...init,headers:h});}
function normalizeClientIp(raw:string):string|null{const value=raw.trim();if(!value||value.length>64||value.includes(",")||value.split("").some(ch=>ch.charCodeAt(0)<=32))return null;if(value.includes(":")){try{const parsed=new URL(`http://[${value}]/`);if(parsed.hostname.startsWith("[")&&parsed.port===""&&parsed.pathname==="/")return parsed.hostname.slice(1,-1).toLowerCase()}catch{}return null}const parts=value.split(".");if(parts.length!==4||parts.some(part=>part.length<1||part.length>3||part.split("").some(ch=>ch<"0"||ch>"9")||Number(part)>255))return null;return parts.map(part=>String(Number(part))).join(".")}
async function resolveVisitor(req:Request){
 const auth=req.headers.get("authorization")??"";
 const bearer=auth.toLowerCase().startsWith("bearer ")?auth.slice(7).trim():"";
 if(bearer){
  if(!PUBLIC)throw new Error("PUBLIC_CONFIG_MISSING");
  const r=await fetch(BASE.replace(/\/$/,"")+"/auth/v1/user",{headers:{apikey:PUBLIC,Authorization:"Bearer "+bearer}});
  if(!r.ok)return {ok:false as const,status:401,error:"Session invalide ou expirée."};
  const user=await r.json();
  if(!user?.id||!user.email_confirmed_at||typeof user.email!=="string")return {ok:false as const,status:403,error:"Une adresse e-mail vérifiée est requise."};
  const pr=await db("profiles?id=eq."+encodeURIComponent(user.id)+"&select=id,role,access_mode&limit=1");
  if(!pr.ok)throw new Error("PROFILE_LOOKUP_FAILED");
  const profile=(await pr.json())[0];
  if(!profile||!["candidate","admin"].includes(profile.role)||(profile.role==="candidate"&&profile.access_mode!=="active"))return {ok:false as const,status:403,error:"Accès réservé aux comptes candidats actifs."};
  return {ok:true as const,visitorKeyHash:await hmac((user.email as string).trim().toLowerCase())};
 }
 const token=req.headers.get("x-ls-visitor-token")??"";
 const parts=token.split(".");
 if(parts.length!==4)return {ok:false as const,status:401,error:"Identité visiteur absente ou ancienne. Rechargez la page."};
 const [id,exp,deviceHash,sig]=parts;
 const now=Math.floor(Date.now()/1000),expires=Number(exp);
 if(!/^[0-9a-f-]{36}$/i.test(id)||!/^[0-9]{10,}$/.test(exp)||!Number.isSafeInteger(expires)||expires<now||expires>now+24*60*60+60||!/^[0-9a-f]{64}$/i.test(deviceHash))return {ok:false as const,status:401,error:"Identité visiteur expirée ou hors durée autorisée. Rechargez la page."};
 const ip=normalizeClientIp(req.headers.get("cf-connecting-ip")??"");
 if(!ip)return {ok:false as const,status:503,error:"Connexion réseau non vérifiable. Rechargez la page."};
 const userAgent=(req.headers.get("user-agent")??"").slice(0,512);
 const expectedDeviceHash=await hmac("daily-exercise-visitor-device:"+ip+"|"+userAgent);
 if(!constantTime(expectedDeviceHash,deviceHash))return {ok:false as const,status:401,error:"Cette identité visiteur appartient à une autre connexion. Rechargez la page."};
 const expected=await hmac(id+"."+exp+"."+deviceHash);
 if(!constantTime(expected,sig))return {ok:false as const,status:401,error:"Identité visiteur invalide."};
 return {ok:true as const,visitorKeyHash:await hmac("guest:"+deviceHash)};
}
async function hmac(value:string){
 const secret=Deno.env.get("DAILY_EXERCISE_HMAC_SECRET")||SERVICE;
 if(secret.length<32)throw new Error("DAILY_EXERCISE_HMAC_SECRET_MISSING");
 const key=await crypto.subtle.importKey("raw",new TextEncoder().encode(secret),{name:"HMAC",hash:"SHA-256"},false,["sign"]);
 const sig=await crypto.subtle.sign("HMAC",key,new TextEncoder().encode(value));
 return Array.from(new Uint8Array(sig),v=>v.toString(16).padStart(2,"0")).join("");
}
function constantTime(a:string,b:string){if(a.length!==b.length)return false;let v=0;for(let i=0;i<a.length;i++)v|=a.charCodeAt(i)^b.charCodeAt(i);return v===0;}


const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
Deno.serve(async(req:Request)=>{const h=cors(req.headers.get("origin")??"");if(!h)return new Response("Origine non autorisée.",{status:403});if(req.method==="OPTIONS")return new Response(null,{status:204,headers:h});if(req.method!=="POST")return reply(405,{ok:false,error:"Méthode non autorisée."},h);let b:Record<string,unknown>;try{b=await req.json();}catch{return reply(400,{ok:false,error:"Données invalides."},h);}const id=String(b.exercise_id??""),selected=Number(b.selected_index),request=String(b.request_id??"");if(id.length<1||id.length>120||!Number.isInteger(selected)||selected<0||selected>3||!UUID.test(request))return reply(400,{ok:false,error:"Réponse ou identifiant invalide."},h);try{const v=await resolveVisitor(req);if(!v.ok)return reply(v.status,{ok:false,error:v.error},h);const today=new Date().toISOString().slice(0,10);const ex=await db(`daily_exercises?id=eq.${encodeURIComponent(id)}&exercise_date=eq.${today}&is_published=eq.true&select=id,answer_index&limit=1`);if(!ex.ok)throw new Error("EXERCISE_LOOKUP_FAILED");const item=(await ex.json())[0];if(!item)return reply(404,{ok:false,error:"Cet exercice n’est plus disponible."},h);const delay=180;const available=new Date(Date.now()+delay*60000).toISOString();const r=await db("rpc/submit_daily_exercise_answer",{method:"POST",body:JSON.stringify({p_visitor_key_hash:v.visitorKeyHash,p_exercise_id:id,p_request_id:request,p_selected_index:selected,p_answer_index:item.answer_index,p_is_correct:selected===item.answer_index,p_correction_available_at:available})});if(!r.ok)throw new Error("EXERCISE_SUBMISSION_FAILED");const out=await r.json();if(out.status==="quota_exhausted")return reply(429,{ok:false,...out,message:"Vos deux essais gratuits sont épuisés. Contactez la Direction pour connaître les modalités d’accès."},h);return reply(200,{ok:true,status:out.status,attempts_used:out.attempts_used,attempts_remaining:out.attempts_remaining,correction_available_at:out.correction_available_at,message:out.status==="duplicate"?"Cette réponse a déjà été enregistrée.":"Réponse enregistrée. La correction sera accessible après le délai prévu."},h);}catch(e){console.error("daily-exercise-submit",e instanceof Error?e.message:"UNKNOWN");return reply(503,{ok:false,error:"Enregistrement de la réponse indisponible. Aucun essai ne doit être considéré comme consommé."},h);}});
