(() => {
 const box=document.getElementById('publicAnnouncementsList');
 const ticker=document.getElementById('publicAnnouncementsTicker');
 const lead=document.getElementById('newsroomLead');
 const count=document.getElementById('publicAnnouncementsCount');
 if(!box)return;
 const make=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!==undefined)e.textContent=String(text);return e;};
 const editorial=[
  {title:'Les inscriptions LS-PSYCHOPEDA sont ouvertes dès maintenant',body:'Les inscriptions à la session de préparation 2027 sont ouvertes dès maintenant. Les candidats peuvent consulter les parcours, les tarifs et les modalités de demande sur le portail officiel. La demande en ligne ne vaut ni paiement confirmé ni validation définitive du dossier.',subject:'Communication LS-PSYCHOPEDA'},
  {title:'Session de préparation 2027 : des parcours adaptés aux concours',body:'LS-PSYCHOPEDA propose des axes de préparation en Logique, Statut général de la Fonction publique, Psychopédagogie, Culture générale et OPAJ, avec des orientations pour les candidats CAFOP, INFAS, concours directs et concours professionnels. Les avis et calendriers officiels des concours restent à consulter auprès des administrations organisatrices.',subject:'Information pédagogique LS-PSYCHOPEDA'},
  {title:'Espace candidat : entraînement et suivi des essais gratuits',body:'Le portail permet aux candidats de créer un compte avec leur adresse e-mail et de retrouver leur espace de travail. Pour les exercices quotidiens évalués, deux essais gratuits sont prévus au total, toutes matières confondues ; le compteur et les corrections différées sont gérés côté serveur.',subject:'Information pratique LS-PSYCHOPEDA'}
 ];
 const bodyNode=body=>{const value=String(body||'');const match=/Source officielle\\s*:\\s*(https:\\/\\/[^\\s]+)/i.exec(value);const p=make('p','');if(!match){p.textContent=value;return p;}let url=match[1];const punctuation=url.match(/[.,;:!?)]$/);if(punctuation){url=url.slice(0,-1);}p.append(document.createTextNode(value.slice(0,match.index)+'Source officielle : '));const a=make('a','',url);a.href=url;a.target='_blank';a.rel='noopener noreferrer';p.append(a);if(punctuation)p.append(document.createTextNode(punctuation[0]));return p;};
 const render=items=>{
  items=items.map(item=>{const title=String(item.title||'');const body=String(item.body||'');if(/inscription/i.test(title+' '+body)&&(/21\s+décembre\s+2026|date\s+à\s+confirmer|ouverture annoncée/i.test(title+' '+body))){return {...item,title:'Les inscriptions LS-PSYCHOPEDA 2027 sont ouvertes dès maintenant',body:'Les inscriptions à la session de préparation 2027 sont ouvertes dès maintenant. Consultez les parcours, les tarifs et les modalités de demande sur le portail officiel. La demande en ligne ne vaut ni paiement confirmé ni validation définitive du dossier.'};}return item;});
  box.replaceChildren();
  const otherItems=items.slice(1);
  if(count)count.textContent=otherItems.length?otherItems.length+' autre'+(otherItems.length>1?'s':'')+' publication'+(otherItems.length>1?'s':''):'Aucune autre publication';
  if(ticker)ticker.textContent=items.slice(0,3).map(x=>x.title).join('  •  ');
  if(lead&&items.length)lead.replaceChildren(make('span','newsroom-kicker','À LA UNE · '+(items[0].subject||'LS-PSYCHOPEDA')),make('h3','',items[0].title),bodyNode(items[0].body));
  for(const item of otherItems){const card=make('article','newsroom-item');card.append(make('h4','',item.title),bodyNode(item.body));box.append(card);}
  if(!otherItems.length)box.append(make('p','note','Aucune autre publication pour le moment.'));
 };
 const config=window.LS_PSYCHOPEDA_CANDIDATE_CONFIG||{};
 if(!config.supabaseUrl||!config.publishableKey){render(editorial);return;}
 fetch(`${config.supabaseUrl}/functions/v1/public-list-announcements`,{headers:{Accept:'application/json',apikey:config.publishableKey}})
  .then(async r=>{const d=await r.json().catch(()=>({}));if(!r.ok||!d.ok)throw new Error(d.error||'Fil d’information indisponible.');return d;})
  .then(d=>render(Array.isArray(d.announcements)&&d.announcements.length?d.announcements:editorial))
  .catch(()=>render(editorial));
})();