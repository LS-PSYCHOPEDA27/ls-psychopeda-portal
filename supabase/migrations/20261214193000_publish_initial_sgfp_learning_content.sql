-- LS-PSYCHOPEDA: première publication pédagogique SGFP en production.
-- Contenus issus des supports LS-PSYCHOPEDA « SGFP thèmes 1 à 4 » et corrigés thèmes 1 et 2.
-- Accès full : réservé aux candidats dont la scolarité est intégralement vérifiée.

do $$
declare c_id uuid;
begin
  select id into c_id from public.courses
  where title = 'SGFP – Fondamentaux et recrutement du fonctionnaire'
    and subject = 'sgfp'
  order by created_at desc limit 1;

  if c_id is null then
    insert into public.courses
      (title, description, is_published, access_level, subject, formation, sort_order)
    values
      ('SGFP – Fondamentaux et recrutement du fonctionnaire',
       'Parcours initial fondé sur les supports pédagogiques LS-PSYCHOPEDA relatifs à la loi n° 2023-892 du 23 novembre 2023 et au décret n° 2025-120 du 26 février 2025. Il couvre les notions générales de la Fonction publique et le recrutement du fonctionnaire.',
       true, 'full', 'sgfp', 'Concours professionnels', 1)
    returning id into c_id;
  else
    update public.courses
       set description = 'Parcours initial fondé sur les supports pédagogiques LS-PSYCHOPEDA relatifs à la loi n° 2023-892 du 23 novembre 2023 et au décret n° 2025-120 du 26 février 2025. Il couvre les notions générales de la Fonction publique et le recrutement du fonctionnaire.',
           is_published = true, access_level = 'full'
     where id = c_id;
  end if;

  if not exists (select 1 from public.lessons where course_id=c_id and title='Leçon 1 – Autour de la Fonction publique') then
    insert into public.lessons
      (course_id,title,content,body_md,position,access_level,is_published)
    values
      (c_id,
       'Leçon 1 – Autour de la Fonction publique',
       'Support et questionnaire de révision sur les notions fondamentales de la Fonction publique.',
       $lesson1$
# Leçon 1 – Autour de la Fonction publique

## Objectifs
À la fin de cette leçon, le candidat doit pouvoir définir la Fonction publique et la déontologie, identifier les textes de référence, distinguer les types de Fonction publique et reconnaître les principaux actes administratifs et organismes publics.

## 1. Notions essentielles
La Fonction publique est l’institution chargée du recrutement et de la gestion de la carrière des fonctionnaires et agents de l’État.

La déontologie de la Fonction publique désigne l’ensemble des règles qui encadrent la carrière et le comportement du fonctionnaire afin de garantir un service public de qualité aux usagers.

## 2. Textes de référence
- Loi n° 2023-892 du 23 novembre 2023 portant Statut général de la Fonction publique.
- Décret n° 2025-120 du 26 février 2025 portant modalités communes d’application du Statut général de la Fonction publique.

## 3. Les deux types de Fonction publique
- Fonction publique d’emploi (ou ouverte) : relation fondée sur un régime contractuel.
- Fonction publique de carrière (ou fermée) : situation statutaire et réglementaire, avec une carrière organisée.

Le support LS-PSYCHOPEDA indique que la Côte d’Ivoire relève du système de carrière.

## 4. Actes et autorités
- La loi et l’ordonnance sont des actes législatifs.
- Le décret et l’arrêté sont des actes réglementaires.
- Le décret relève du Président de la République.
- Un arrêté peut notamment être pris par un ministre, un préfet ou un maire.

## 5. Établissements publics nationaux
Un établissement public national (EPN) est une personne morale de droit public disposant d’une autonomie administrative et financière et chargée d’une mission de service public. Le support distingue notamment les EPA, les établissements publics hospitaliers nationaux, les EPIC et les structures assimilées.

## À retenir
La référence centrale est la loi n° 2023-892 du 23 novembre 2023, complétée par le décret n° 2025-120 du 26 février 2025. Il faut savoir distinguer Fonction publique d’emploi et Fonction publique de carrière, actes législatifs et réglementaires, administration centrale, services extérieurs, EPN et sociétés d’État.

## Questions d’application
1. Définissez la Fonction publique.
2. Que signifie la déontologie de la Fonction publique ?
3. Citez la loi et le décret de référence.
4. Distinguez Fonction publique d’emploi et Fonction publique de carrière.
5. Citez deux actes législatifs et deux actes réglementaires.
6. Que signifie EPN ? Donnez deux exemples.
$lesson1$,
       1,'full',true);
  end if;

  if not exists (select 1 from public.lessons where course_id=c_id and title='Leçon 2 – Le recrutement du fonctionnaire') then
    insert into public.lessons
      (course_id,title,content,body_md,position,access_level,is_published)
    values
      (c_id,
       'Leçon 2 – Le recrutement du fonctionnaire',
       'Synthèse et questionnaire de révision sur les voies de recrutement, les conditions d’accès et les étapes conduisant à la titularisation.',
       $lesson2$
# Leçon 2 – Le recrutement du fonctionnaire

## Objectifs
Comprendre les voies de recrutement, connaître les conditions générales d’accès et présenter le cheminement du candidat admis jusqu’à la titularisation.

## 1. Les voies de recrutement
Le support LS-PSYCHOPEDA présente deux modes :
- la voie normale du concours (sur épreuves ou sur titres) ;
- la voie dérogatoire prévue par décret.

Les modalités de chaque concours sont fixées par voie réglementaire. Pour les concours liés à un titre ou diplôme délivré par un établissement de formation (ex. CAFOP, INFAS, ENS), l’organisation associe le ministère technique compétent et le ministère chargé de la Fonction publique.

## 2. Les conditions générales d’accès
Le questionnaire et son corrigé recensent sept conditions générales :
1. Avoir la nationalité ivoirienne.
2. Jouir de ses droits civiques et être de bonne moralité.
3. Être reconnu indemne de toute affection grave ou contagieuse, selon les textes applicables.
4. Remplir les conditions d’âge fixées par décret en Conseil des ministres.
5. Remplir les conditions d’aptitude physique et mentale exigées pour l’emploi.
6. Posséder le diplôme ou titre requis.
7. Être immatriculé à la Couverture maladie universelle.

Le support rappelle que l’âge minimum est de 18 ans et présente les plafonds suivants : grades D1 à A3, 40 ans ; grades A4 à A7, 45 ans. Ces indications doivent être lues avec les textes réglementaires applicables au concours concerné.

## 3. Après l’admission
Le cheminement pédagogique décrit dans le support est le suivant :
1. Admission au concours.
2. Formation, lorsqu’elle est prévue.
3. Mise à disposition d’un ministère.
4. Affectation à un service et première prise de service.
5. Nomination dans un emploi permanent en qualité de fonctionnaire stagiaire.
6. Stage probatoire (durée maximale indiquée dans le support : douze mois).
7. Titularisation lorsque les résultats du stage sont probants.

La titularisation confère définitivement un grade et la qualité de fonctionnaire.

## 4. Suspension ou annulation de l’admission
Le support de correction indique que des faits graves susceptibles de justifier la révocation d’un fonctionnaire peuvent conduire à une suspension ou une annulation dans les conditions et délais prévus par les textes. Il mentionne notamment une période de cinq ans précédant l’admission et un délai de deux mois pour régler la situation d’un candidat suspendu. Se référer au texte réglementaire en vigueur pour toute situation individuelle.

## Questions d’application
1. Quels sont les deux modes de recrutement du fonctionnaire ?
2. Combien de conditions générales d’accès sont recensées dans le support ? Citez-les.
3. Quelle autorité fixe les modalités de chaque concours ?
4. Quelles sont les étapes entre l’admission et la titularisation ?
5. Quelle différence existe-t-il entre fonctionnaire stagiaire et fonctionnaire titularisé ?
6. Pourquoi la titularisation est-elle une étape déterminante ?
$lesson2$,
       2,'full',true);
  end if;

  if not exists (
    select 1 from public.homework_assignments
    where title='Exercice 1 – Fondamentaux du SGFP et recrutement'
      and subject='sgfp'
  ) then
    insert into public.homework_assignments
      (title,instructions,subject,formation,assignment_type,is_published)
    values
      ('Exercice 1 – Fondamentaux du SGFP et recrutement',
       'Répondez sans consulter le corrigé. 1) Citez la loi portant Statut général de la Fonction publique et son décret d’application commun. 2) Distinguez Fonction publique d’emploi et Fonction publique de carrière. 3) Citez les deux voies de recrutement du fonctionnaire. 4) Donnez quatre conditions générales d’accès. 5) Présentez dans l’ordre les étapes allant de l’admission à la titularisation. Rédigez des réponses complètes et justifiez les réponses lorsque cela est demandé.',
       'sgfp','Concours professionnels','devoir',true);
  end if;
end $$;
