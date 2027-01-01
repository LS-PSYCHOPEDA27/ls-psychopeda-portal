/* AÏKPA — assistant pédagogique préprogrammé, sans service IA externe. */
(() => {
  "use strict";
  if (document.getElementById("aikpa-assistant")) return;

  const style = document.createElement("style");
  style.textContent = `
    #aikpa-assistant{position:fixed;right:18px;bottom:18px;z-index:9999;font:14px/1.5 Inter,Arial,sans-serif;color:#fff}
    #aikpa-launch{border:0;border-radius:999px;padding:13px 18px;background:#f39a62;color:#171717;font-weight:900;box-shadow:0 8px 30px #0006;cursor:pointer}
    #aikpa-panel{display:none;position:absolute;right:0;bottom:62px;width:min(370px,calc(100vw - 28px));height:min(560px,calc(100dvh - 110px));background:#151d25;border:1px solid #526071;border-radius:20px;box-shadow:0 18px 55px #0009;overflow:hidden;flex-direction:column}
    #aikpa-panel.open{display:flex}
    #aikpa-head{padding:14px 16px;background:linear-gradient(110deg,#0d5733,#7a3a12);display:flex;justify-content:space-between;align-items:center;gap:10px}
    #aikpa-head strong{display:block;font-size:16px}#aikpa-head small{color:#f3e8dc}
    #aikpa-close{border:1px solid #ffffff66;background:#ffffff18;color:white;border-radius:9px;padding:5px 10px;cursor:pointer}
    #aikpa-log{padding:14px;overflow:auto;flex:1;display:flex;flex-direction:column;gap:10px}
    .aikpa-msg{padding:10px 12px;border-radius:13px;max-width:94%;white-space:pre-wrap;overflow-wrap:anywhere}
    .aikpa-bot{background:#26313d;align-self:flex-start}.aikpa-user{background:#75401e;align-self:flex-end}
    #aikpa-quick{padding:0 12px 10px;display:flex;gap:7px;overflow:auto}
    #aikpa-quick button{white-space:nowrap;border:1px solid #596575;border-radius:99px;background:#202b36;color:#fff;padding:7px 10px;cursor:pointer;font-size:12px}
    #aikpa-form{display:flex;gap:7px;padding:10px;border-top:1px solid #394653}
    #aikpa-input{min-width:0;flex:1;border:1px solid #526071;border-radius:10px;background:#0d141b;color:#fff;padding:10px}
    #aikpa-send{border:0;border-radius:10px;background:#f39a62;color:#171717;font-weight:800;padding:0 13px;cursor:pointer}
    #aikpa-disclaimer{font-size:10px;color:#aeb8c2;padding:0 12px 9px}
    @media(max-width:480px){#aikpa-assistant{right:10px;bottom:10px}#aikpa-panel{right:-2px;width:calc(100vw - 20px);height:min(570px,calc(100dvh - 90px))}}
  `;
  document.head.appendChild(style);

  const root = document.createElement("div");
  root.id = "aikpa-assistant";
  root.innerHTML = `
    <section id="aikpa-panel" role="dialog" aria-label="Assistant pédagogique AÏKPA" aria-modal="false">
      <header id="aikpa-head"><div><strong>AÏKPA · Coach LS-PSYCHOPEDA</strong><small>Assistant pédagogique préprogrammé</small></div><button id="aikpa-close" type="button" aria-label="Fermer">✕</button></header>
      <div id="aikpa-log" aria-live="polite"></div>
      <div id="aikpa-quick" aria-label="Questions rapides">
        <button type="button" data-question="Présente les filières">Les filières</button>
        <button type="button" data-question="Quel est le programme CAFOP ?">Programme CAFOP</button>
        <button type="button" data-question="Quel est le programme INFAS ?">Programme INFAS</button>
        <button type="button" data-question="Comment contacter LS-PSYCHOPEDA ?">Contact</button>
      </div>
      <form id="aikpa-form"><input id="aikpa-input" maxlength="500" placeholder="Écrivez votre question…" aria-label="Votre question" required><button id="aikpa-send" type="submit">Envoyer</button></form>
      <div id="aikpa-disclaimer">Réponses préprogrammées : AÏKPA ne dispose pas encore d'une IA conversationnelle connectée.</div>
    </section>
    <button id="aikpa-launch" type="button" aria-expanded="false" aria-controls="aikpa-panel">💬 Parler à AÏKPA</button>
  `;
  document.body.appendChild(root);

  const panel = root.querySelector("#aikpa-panel");
  const launch = root.querySelector("#aikpa-launch");
  const log = root.querySelector("#aikpa-log");
  const input = root.querySelector("#aikpa-input");
  const form = root.querySelector("#aikpa-form");
  const close = () => { panel.classList.remove("open"); launch.setAttribute("aria-expanded", "false"); launch.focus(); };
  launch.addEventListener("click", () => {
    const opened = panel.classList.toggle("open");
    launch.setAttribute("aria-expanded", String(opened));
    if (opened) { if (!log.children.length) reply("Bonjour ! Je suis AÏKPA, votre assistant et Coach de la plateforme LS-PSYCHOPEDA. Je peux vous orienter sur les filières, les matières et le fonctionnement de la plateforme. Choisissez une question ou écrivez votre demande."); input.focus(); }
  });
  root.querySelector("#aikpa-close").addEventListener("click", close);

  function add(text, who) {
    const node = document.createElement("div");
    node.className = "aikpa-msg " + (who === "user" ? "aikpa-user" : "aikpa-bot");
    node.textContent = text;
    log.appendChild(node);
    log.scrollTop = log.scrollHeight;
  }
  function reply(text) { add(text, "bot"); }

  const answers = [
    {keys:["filiere","filières","concours","formation"], text:"LS-PSYCHOPEDA accompagne quatre filières :\n• CAFOP\n• INFAS (Infirmiers et Auxiliaires)\n• Concours directs\n• Concours professionnels\n\nDites-moi la filière qui vous intéresse pour découvrir les matières."},
    {keys:["cafop"], text:"Préparation CAFOP : Français, Mathématiques, Culture générale et Tests psychotechniques. Le parcours pédagogique prévu s'organise sur 12 semaines avec cours, exercices, corrigés et concours blancs."},
    {keys:["infas"], text:"Préparation INFAS : les matières varient selon le parcours. Pour les candidats infirmiers : Français, Culture générale et Biologie. Pour les auxiliaires, le programme peut aussi inclure Mathématiques et ECM. Précisez votre option pour une orientation plus exacte."},
    {keys:["direct","opaj","mise au net","mise au net"], text:"Concours directs : les axes de préparation LS-PSYCHOPEDA sont OPAJ, Mise au Net, Culture générale et Logique. Le contenu précis dépend du concours visé."},
    {keys:["professionnel","professionnels"], text:"Concours professionnels : l'accompagnement est à adapter au corps, au grade et à la spécialité du concours. Je ne dispose pas ici d'un programme officiel unique valable pour tous les concours professionnels. Contactez l'équipe pour préciser votre concours."},
    {keys:["12 semaines","douze semaines","méthode","programme"], text:"La démarche pédagogique prioritaire CAFOP est organisée sur 12 semaines : cours structurés, exercices d'application, corrigés expliqués et concours blancs. Les autres filières sont accompagnées selon leurs matières et leurs besoins."},
    {keys:["horaire","horaires","cours","planning"], text:"Les horaires peuvent évoluer selon le calendrier des séances. Pour éviter de vous communiquer une ancienne programmation, consultez les annonces du portail ou demandez confirmation à l'équipe LS-PSYCHOPEDA sur WhatsApp."},
    {keys:["inscription","inscrire","inscrire","tarif","prix","paiement"], text:"Pour une inscription ou une question sur les frais, consultez les informations affichées sur le portail officiel. N'effectuez aucun dépôt sur la seule base d'un message non confirmé : les paiements doivent être vérifiés par l'administration."},
    {keys:["contact","whatsapp","téléphone","telephone"], text:"Vous pouvez joindre l'équipe LS-PSYCHOPEDA sur WhatsApp au 07 08 61 31 75. Lien direct : https://wa.me/2250708613175"},
    {keys:["site","portail","plateforme"], text:"Vous êtes sur le portail officiel LS-PSYCHOPEDA : https://ls-psychopeda27.github.io/ls-psychopeda-portal/ . Explorez les rubriques et les annonces pour consulter les informations disponibles."},
    {keys:["challenge"], text:"Le nom officiel des évaluations et défis pédagogiques est « LS-PSYCHOPEDA CHALLENGE ». Suivez les annonces du portail et les consignes communiquées dans votre groupe."}
  ];
  function normalize(s) {
    return s.toLocaleLowerCase("fr").normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9 ]/g, " ").replace(/\s+/g, " ").trim();
  }
  function answer(question) {
    const q = normalize(question);
    if (/^(bonjour|salut|bonsoir|hello)/.test(q)) return "Bonjour et bienvenue sur LS-PSYCHOPEDA ! Quelle filière préparez-vous : CAFOP, INFAS, concours directs ou concours professionnels ?";
    const found = answers.map(item => ({item, match: item.keys.map(normalize).filter(key => q.includes(key)).sort((a,b) => b.length-a.length)[0]})).filter(x => x.match).sort((a,b) => b.match.length-a.match.length)[0];
    if (found) return found.item.text;
    return "Je n'ai pas encore de réponse préprogrammée suffisamment fiable à cette question. Pour éviter de vous induire en erreur, je vous invite à contacter l'équipe LS-PSYCHOPEDA sur WhatsApp au 07 08 61 31 75 : https://wa.me/2250708613175 .";
  }
  function ask(q) {
    const question = q.trim();
    if (!question) return;
    add(question, "user");
    reply(answer(question));
  }
  form.addEventListener("submit", event => { event.preventDefault(); ask(input.value); input.value = ""; input.focus(); });
  root.querySelectorAll("[data-question]").forEach(button => button.addEventListener("click", () => ask(button.dataset.question)));
})();
