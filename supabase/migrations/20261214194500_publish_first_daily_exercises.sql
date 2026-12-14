-- Premiers exercices quotidiens LS-PSYCHOPEDA publiés en PRODUCTION.
-- Les trois questions reprennent des supports déjà utilisés dans la vitrine et les échanges pédagogiques.
-- La limite globale de deux essais est appliquée par le backend daily-exercise-submit.

insert into public.daily_exercises
  (id, exercise_date, subject, title, question, options, answer_index, explanation, position, is_published)
values
  ('ls27-logic-' || to_char(current_date,'YYYYMMDD'), current_date, 'logique',
   'Défi logique – La suite qui double',
   'Complétez la suite : 3 – 6 – 12 – 24 – ?',
   '["36","42","48","54"]'::jsonb, 2,
   'Chaque terme est obtenu en multipliant le précédent par 2 : 3×2=6, 6×2=12, 12×2=24 ; donc 24×2=48.',
   1, true),
  ('ls27-sgfp-' || to_char(current_date,'YYYYMMDD'), current_date, 'sgfp',
   'Défi SGFP – Le texte de référence',
   'Quelle loi porte le Statut général de la Fonction publique en Côte d’Ivoire selon le support LS-PSYCHOPEDA ?',
   '["La loi n° 2022-636 du 11 septembre 2022","La loi n° 2023-892 du 23 novembre 2023","La loi n° 93-608 du 2 juillet 1993","La loi n° 92-570 du 11 septembre 1992"]'::jsonb, 1,
   'Le support de cours indique la loi n° 2023-892 du 23 novembre 2023 comme texte portant Statut général de la Fonction publique.',
   2, true),
  ('ls27-psycho-' || to_char(current_date,'YYYYMMDD'), current_date, 'psychopedagogie',
   'Défi psychopédagogie – Connaître l’enfant',
   'Selon le principe pédagogique étudié, quelle démarche doit précéder le choix des efforts que l’on peut exiger d’un enfant ?',
   '["Exiger immédiatement le même effort de tous","Connaître l’enfant puis chercher à le comprendre","Sanctionner avant d’observer","Éviter toute évaluation"]'::jsonb, 1,
   'Il faut d’abord connaître l’enfant, puis le comprendre. Cette connaissance aide l’éducateur à déterminer la quantité et la qualité d’effort adaptées à ses capacités et à sa situation.',
   3, true)
on conflict (id) do update set
  exercise_date=excluded.exercise_date,
  subject=excluded.subject,
  title=excluded.title,
  question=excluded.question,
  options=excluded.options,
  answer_index=excluded.answer_index,
  explanation=excluded.explanation,
  position=excluded.position,
  is_published=true,
  updated_at=now();
