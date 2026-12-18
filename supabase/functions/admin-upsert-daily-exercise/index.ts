import "jsr:@supabase/functions-js/edge-runtime.d.ts";
const BASE=(Deno.env.get("SUPABASE_URL")??"").replace(/\/$/,"");
function key(jsonName:string,...legacy:string[]):string{
 const raw=Deno.env.get(jsonName);
 if(raw){try{const v=JSON.parse(raw);const k=v.default??Object.values(v)[0];if(typeof k==="string"&&k.length>20)return k;}catch{}}
 for(const n of legacy){const k=Deno.env.get(n)??"";if(k.length>20)return k;}
 return "";
}
const SERVICE=key("SUPABASE_SECRET_KEYS","SUPABASE_SECRET_KEY","SUPABASE_SERVICE_ROLE_KEY");
const PUBLIC=key("SUPABASE_PUBLISHABLE_KEYS","SUPABASE_PUBLISHABLE_KEY","SUPABASE_ANON_KEY");
const ORIGINS=new Set(["https://ls-psychopeda27.github.io","http://localhost:4173","http://127.0.0.1:4173"]);
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
function cors(o:string){return {"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff","Access-Control-Allow-Origin":o,"Access-Control-Allow-Methods":"GET, POST, OPTIONS","Access-Control-Allow-Headers":"Content-Type, Authorization, apikey","Vary":"Origin"};}
function out(s:number,b:Record<string,unknown>,h:HeadersInit){return new Response(JSON.stringify(b),{status:s,headers:h});}
function dbHeaders(){const h=new Headers({apikey:SERVICE,"Content-Type":"application/json"});if(!SERVICE.startsWith("sb_secret_"))h.set("Authorization",`Bearer ${SERVICE}`);return h;}
async function db(path:string,init:RequestInit={}){if(!BASE.startsWith("https://")||!SERVICE||!PUBLIC)throw new Error("SERVER_CONFIG_MISSING");const h=new Headers(init.headers);h.set("apikey",SERVICE);h.set("Content-Type","application/json");if(!SERVICE.startsWith("sb_secret_"))h.set("Authorization",`Bearer ${SERVICE}`);return fetch(`${BASE}/rest/v1/${path}`,{...init,headers:h});}
async function admin(req:Request){
 const token=req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];if(!token)return {ok:false as const,status:401,error:"Session administrateur requise."};
 const who=await fetch(`${BASE}/auth/v1/user`,{headers:{apikey:PUBLIC,Authorization:`Bearer ${token}`}});if(!who.ok)return {ok:false as const,status:401,error:"Session invalide."};
 const user=await who.json();if(typeof user?.id!=="string"||!UUID.test(user.id))return {ok:false as const,status:401,error:"Utilisateur non authentifié."};
 const h=dbHeaders();const p=await fetch(`${BASE}/rest/v1/profiles?id=eq.${encodeURIComponent(user.id)}&select=role&limit=1`,{headers:h});if(!p.ok)throw new Error("ADMIN_ROLE_LOOKUP_FAILED");
 if((await p.json())[0]?.role!=="admin")return {ok:false as const,status:403,error:"Droits administrateur requis."};
 return {ok:true as const,user};
}

const SUBJECTS=new Set(["logique","sgfp","psychopedagogie"]);
const clean=(v:unknown,max:number)=>String(v??"").trim().replace(/[\u0000-\u001f\u007f]/g,"").slice(0,max);
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin")??"";if(!ORIGINS.has(origin))return new Response("Origine non autorisée.",{status:403});const h=cors(origin);
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:h});if(req.method!=="POST")return out(405,{ok:false,error:"Méthode non autorisée."},h);
 try{
  const a=await admin(req);if(!a.ok)return out(a.status,{ok:false,error:a.error},h);
  const raw=await req.text();if(new TextEncoder().encode(raw).byteLength>12000)return out(413,{ok:false,error:"Données trop volumineuses."},h);
  let b:Record<string,unknown>;try{b=JSON.parse(raw||"{}");}catch{return out(400,{ok:false,error:"Données invalides."},h);}
  const id=clean(b.id,120),date=clean(b.exercise_date,10),subject=clean(b.subject,40),title=clean(b.title,180),question=clean(b.question,4000),explanation=clean(b.explanation,5000);
  const options=Array.isArray(b.options)?b.options.map(v=>clean(v,500)):null;
  const answer=Number(b.answer_index),published=b.is_published===true;
  if(id.length<1||!/^\d{4}-\d{2}-\d{2}$/.test(date)||Number.isNaN(Date.parse(date+"T00:00:00Z"))||!SUBJECTS.has(subject)||title.length<3||question.length<5||explanation.length<3||!options||options.length!==4||options.some(v=>v.length<1)||!Number.isInteger(answer)||answer<0||answer>3){
   return out(400,{ok:false,error:"Vérifiez la date, la matière, le titre, la question, les quatre choix et la bonne réponse."},h);
  }
  const payload={id,exercise_date:date,subject,title,question,options,answer_index:answer,explanation,is_published:published,created_by:a.user.id,updated_at:new Date().toISOString()};
  const r=await db("daily_exercises?on_conflict=id",{method:"POST",headers:{"Prefer":"resolution=merge-duplicates,return=representation"},body:JSON.stringify(payload)});
  if(!r.ok){const detail=await r.text();console.error("admin-upsert-daily-exercise database error",r.status,detail.slice(0,300));return out(503,{ok:false,error:"Enregistrement du QCM indisponible."},h);}
  const rows=await r.json();if(!Array.isArray(rows)||!rows[0]?.id)return out(503,{ok:false,error:"Enregistrement non confirmé par la base."},h);
  return out(200,{ok:true,exercise:rows[0]},h);
 }catch(e){console.error("admin-upsert-daily-exercise",e instanceof Error?e.message:"UNKNOWN");return out(503,{ok:false,error:"Enregistrement du QCM indisponible."},h);}
});
