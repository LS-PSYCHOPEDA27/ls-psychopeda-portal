-- Ajout des thèmes 3 et 4 du support SGFP LS-PSYCHOPEDA.
-- Idempotent : ne duplique ni les leçons ni le devoir s'ils existent déjà.
do $$
declare c_id uuid;
begin
  select id into c_id from public.courses
  where title='SGFP – Fondamentaux et recrutement du fonctionnaire'
    and subject='sgfp'
  order by created_at desc limit 1;
  if c_id is null then raise exception 'SGFP course not found'; end if;

  if not exists(select 1 from public.lessons where course_id=c_id and title='Leçon 3 – Le fonctionnaire') then
    insert into public.lessons(course_id,title,content,body_md,position,access_level,is_published)
    values(c_id,'Leçon 3 – Le fonctionnaire',
      'Définition du fonctionnaire, situation juridique, régime applicable et distinction avec le fonctionnaire stagiaire.',
      $l3$
# Leçon 3 – Le fonctionnaire

## Objectifs
Définir le fonctionnaire, identifier les éléments qui le caractérisent et distinguer sa situation de celle d’un stagiaire ou d’un salarié du secteur privé.

## 1. Définition
Selon le support LS-PSYCHOPEDA, le fonctionnaire est une personne nommée à titre permanent pour occuper un emploi dans l’administration centrale de l’État, ses services extérieurs ou les établissements publics de l’État, puis titularisée après un stage probatoire dans un grade de la hiérarchie administrative.

## 2. Les éléments caractéristiques
Le support retient quatre éléments :
1. L’occupation d’un emploi administratif.
2. La nomination à titre permanent.
3. La titularisation dans un grade.
4. La soumission au Statut général de la Fonction publique, sous réserve des statuts particuliers.

## 3. Situation juridique
La situation du fonctionnaire est statutaire et réglementaire. Il est soumis aux textes qui organisent son emploi et sa carrière.

Le travailleur du secteur privé relève principalement du Code du travail et des règles de son contrat de travail.

## 4. Fonctionnaire stagiaire et fonctionnaire titularisé
Le fonctionnaire stagiaire a été nommé dans un emploi permanent mais n’a pas encore été titularisé. Le fonctionnaire titularisé a acquis définitivement un grade après un stage probatoire jugé satisfaisant.

## 5. Statuts particuliers
Le support signale que certaines catégories, notamment les corps préfectoral, diplomatique et la magistrature, relèvent de statuts particuliers. Il faut donc éviter de généraliser l’application du statut général à tous les agents publics.

## À retenir
La nomination confère la qualité de fonctionnaire stagiaire ; la titularisation confère définitivement un grade et la qualité de fonctionnaire au sens du statut général.

## Questions d’application
1. Définissez le fonctionnaire.
2. Citez les quatre éléments caractéristiques.
3. Quelle est sa situation juridique ?
4. Distinguez fonctionnaire stagiaire et fonctionnaire titularisé.
5. Pourquoi certains corps relèvent-ils de statuts particuliers ?
$l3$,3,'full',true);
  end if;

  if not exists(select 1 from public.lessons where course_id=c_id and title='Leçon 4 – Classification et profil de carrière') then
    insert into public.lessons(course_id,title,content,body_md,position,access_level,is_published)
    values(c_id,'Leçon 4 – Classification et profil de carrière',
      'Les catégories hiérarchiques, les grades, les classes et les principes de progression de carrière présentés dans le support LS-PSYCHOPEDA.',
      $l4$
# Leçon 4 – Classification et profil de carrière

## Objectifs
Identifier les catégories hiérarchiques, ordonner les catégories, reconnaître les grades et présenter les classes de carrière.

## 1. Les catégories
Le support pédagogique distingue quatre catégories : A, B, C et D. L’ordre hiérarchique croissant est D, C, B, A.

## 2. Les grades présentés dans le support
- Catégorie A : A3, A4, A5, A6 et A7.
- Catégorie B : B1, B2 et B3.
- Catégorie C : C1, C2 et C3.
- Catégorie D : D1 et D2.

Un grade est identifié par une lettre majuscule correspondant à la catégorie, suivie d’un chiffre.

## 3. Les classes et échelons
Le document LS-PSYCHOPEDA présente quatre classes dans l’ordre croissant :
- deuxième classe : 4 échelons ;
- première classe : 3 échelons ;
- classe principale : 3 échelons ;
- classe exceptionnelle : 3 échelons.

## 4. Nature des fonctions
Le résumé pédagogique associe :
- Catégorie A : conception, direction et supervision ;
- Catégorie B : application ;
- Catégories C et D : fonctions d’exécution, avec des niveaux de qualification distincts.

Ces repères doivent être étudiés avec les textes et tableaux réglementaires en vigueur pour le corps concerné.

## 5. Nomination et titularisation
Le support distingue les effets de la nomination et de la titularisation. La nomination attribue un emploi permanent et la qualité de fonctionnaire stagiaire, sous réserve de l’existence d’un emploi vacant. La titularisation confère définitivement un grade.

## À retenir
Mémorisez les quatre catégories, leur ordre hiérarchique, les grades associés et les quatre classes. Ne confondez pas nomination et titularisation.

## Questions d’application
1. Citez les quatre catégories hiérarchiques.
2. Classez-les dans l’ordre croissant.
3. Donnez les grades des catégories A, B, C et D selon le support.
4. Citez les quatre classes dans l’ordre croissant.
5. Quelle différence existe-t-il entre nomination et titularisation ?
$l4$,4,'full',true);
  end if;

  if not exists(select 1 from public.homework_assignments where title='Exercice 2 – Le fonctionnaire et la classification' and subject='sgfp') then
    insert into public.homework_assignments(title,instructions,subject,formation,assignment_type,is_published)
    values('Exercice 2 – Le fonctionnaire et la classification',
      'Traitez les questions sans consulter le corrigé : 1) Définissez le fonctionnaire. 2) Citez ses quatre éléments caractéristiques. 3) Distinguez fonctionnaire stagiaire et fonctionnaire titularisé. 4) Citez les catégories hiérarchiques dans l’ordre croissant. 5) Classez les grades A, B, C et D selon le support. 6) Citez les quatre classes et leur nombre d’échelons. 7) Expliquez la différence entre nomination et titularisation.',
      'sgfp','Concours professionnels','devoir',true);
  end if;
end $$;