import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const BASE = Deno.env.get("SUPABASE_URL") ?? "";
function key(single: string, plural: string, legacy: string): string {
  const one = Deno.env.get(single); if (one) return one;
  const many = Deno.env.get(plural);
  if (many) { try { const p = JSON.parse(many); if (typeof p === "string") return p; if (p && typeof p.default === "string") return p.default; } catch {} }
  return Deno.env.get(legacy) ?? "";
}
const SERVICE = key("SUPABASE_SECRET_KEY","SUPABASE_SECRET_KEYS","SUPABASE_SERVICE_ROLE_KEY");
const PUBLIC = key("SUPABASE_PUBLISHABLE_KEY","SUPABASE_PUBLISHABLE_KEYS","SUPABASE_ANON_KEY");
const ORIGINS = new Set(["https://ls-psychopeda27.github.io"]);
const CATEGORIES = ["cafop","infas","concours_directs","concours_professionnels","ls_psychopeda"];
function headers(origin: string) { return ORIGINS.has(origin) ? {"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"Content-Type, Authorization, apikey","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"} : null; }
function reply(status:number, body:Record<string,unknown>, h:Record<string,string>) { return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff",...h}}); }
async function db(path:string, init:RequestInit={}) {
  if(!BASE.startsWith("https://")||!SERVICE) throw new Error("SERVER_CONFIG_MISSING");
  const h=new Headers(init.headers); h.set("apikey",SERVICE); h.set("Content-Type","application/json");
  if(!SERVICE.startsWith("sb_secret_")) h.set("Authorization",`Bearer ${SERVICE}`);
  return fetch(`${BASE.replace(/\/$/,"")}/rest/v1/${path}`,{...init,headers:h});
}
async function requireAdmin(req:Request) {
  const token=req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
  if(!token) return {ok:false as const,status:401,error:"Session administrateur requise."};
  if(!PUBLIC) throw new Error("AUTH_CONFIG_MISSING");
  const u=await fetch(`${BASE.replace(/\/$/,"")}/auth/v1/user`,{headers:{apikey:PUBLIC,Authorization:`Bearer ${token}`}});
  if(!u.ok) return {ok:false as const,status:401,error:"Session invalide."};
  const user=await u.json(); if(!user?.id) return {ok:false as const,status:401,error:"Utilisateur non authentifié."};
  const p=await db(`profiles?id=eq.${encodeURIComponent(user.id)}&select=role&limit=1`);
  if(!p.ok) throw new Error("ADMIN_ROLE_LOOKUP_FAILED");
  if((await p.json())?.[0]?.role!=="admin") return {ok:false as const,status:403,error:"Droits administrateur requis."};
  return {ok:true as const,user};
}
Deno.serve(async(req:Request)=>{
  const h=headers(req.headers.get("origin")??""); if(!h)return new Response("Origine non autorisée.",{status:403});
  if(req.method==="OPTIONS")return new Response(null,{status:204,headers:h});
  if(req.method!=="POST")return reply(405,{ok:false,error:"Méthode non autorisée."},h);
  const raw=await req.text(); if(new TextEncoder().encode(raw).byteLength>40000)return reply(413,{ok:false,error:"Requête trop volumineuse."},h);
  let b:Record<string,unknown>;try{b=JSON.parse(raw||"{}");}catch{return reply(400,{ok:false,error:"Données invalides."},h);}
  try{
    const auth=await requireAdmin(req);if(!auth.ok)return reply(auth.status,{ok:false,error:auth.error},h);
    const action=String(b.action??"");
    const category=String(b.category??"");
    if(!CATEGORIES.includes(category))return reply(400,{ok:false,error:"Catégorie invalide."},h);
    if(action==="source"){
      const name=String(b.name??"").trim(), url=String(b.url??"").trim();
      const sourceType=String(b.source_type??"institutional"), trust=String(b.trust_level??"unverified");
      if(name.length<2||name.length>180)return reply(400,{ok:false,error:"Nom de source invalide."},h);
      if(url&&!/^https:\/\//i.test(url))return reply(400,{ok:false,error:"L’adresse de la source doit utiliser HTTPS."},h);
      if(!["institutional","internal","other"].includes(sourceType)||!["official","verified","unverified"].includes(trust))return reply(400,{ok:false,error:"Paramètres de source invalides."},h);
      if(trust==="official"&&!url)return reply(400,{ok:false,error:"Une source officielle doit avoir une adresse HTTPS."},h);
      const r=await db("info_sources",{method:"POST",headers:{"Prefer":"return=representation"},body:JSON.stringify({name,category,source_type:sourceType,url:url||null,trust_level:trust,is_active:true})});
      if(!r.ok)throw new Error("SOURCE_SAVE_FAILED");
      return reply(200,{ok:true,source:(await r.json())?.[0]??null},h);
    }
    if(action==="article"){
      const sourceId=String(b.source_id??""),title=String(b.title??"").trim();
      const summary=String(b.summary??"").trim(),content=String(b.content??"").trim(),sourceUrl=String(b.source_url??"").trim();
      const sourceDate=b.source_published_at==null||b.source_published_at===""?null:String(b.source_published_at);
      if(sourceDate!==null&&Number.isNaN(Date.parse(sourceDate)))return reply(400,{ok:false,error:"Date du communiqué invalide."},h);
      if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(sourceId))return reply(400,{ok:false,error:"Source obligatoire."},h);
      if(title.length<3||title.length>180||summary.length>4000||content.length>30000||(!summary&&!content))return reply(400,{ok:false,error:"Titre ou contenu invalide."},h);
      if(sourceUrl&&!/^https:\/\//i.test(sourceUrl))return reply(400,{ok:false,error:"L’adresse de la source doit utiliser HTTPS."},h);
      const sr=await db(`info_sources?id=eq.${encodeURIComponent(sourceId)}&select=id,category,is_active,url&limit=1`);
      if(!sr.ok)throw new Error("SOURCE_LOOKUP_FAILED");
      const source=(await sr.json())?.[0];
      if(!source||!source.is_active||source.category!==category)return reply(400,{ok:false,error:"Source inactive ou catégorie différente."},h);
      const finalUrl=sourceUrl||source.url||"";
      if(!/^https:\/\//i.test(finalUrl))return reply(400,{ok:false,error:"Une URL HTTPS officielle est obligatoire."},h);
      const r=await db("info_articles",{method:"POST",headers:{"Prefer":"return=representation"},body:JSON.stringify({source_id:sourceId,category,title,summary:summary||null,content:content||null,source_url:finalUrl,source_published_at:sourceDate,status:"collected",confidence:"unverified",created_by:auth.user.id})});
      if(!r.ok)throw new Error("ARTICLE_SAVE_FAILED");
      return reply(200,{ok:true,article:(await r.json())?.[0]??null,message:"Information enregistrée en collecte. Elle n’est pas publiée."},h);
    }
    return reply(400,{ok:false,error:"Action invalide."},h);
  }catch(e){console.error("admin-save-info-item",e instanceof Error?e.message:"UNKNOWN");return reply(503,{ok:false,error:"Enregistrement indisponible."},h);}
});
