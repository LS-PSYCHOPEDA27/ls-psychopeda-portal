# Dossier complémentaire — RPC administratives, audit et Premium

Date : 2026-12-27
Dépôt : `LS-PSYCHOPEDA27/ls-psychopeda-portal`
Branche : `sec-remediation-20261227-prod`
Statut : `SPECIFICATION DE REMÉDIATION — NON EXÉCUTABLE — NON DÉPLOYÉE`

## 1. Périmètre et garantie de séparation

Ce dossier complète la revue PRODUCTION du 27 décembre 2026. Il est préparé sur la branche GitHub de remédiation uniquement.

- Aucun changement n'a été appliqué à Supabase PRODUCTION.
- Aucune migration n'a été exécutée dans TEST ou PRODUCTION pendant cette préparation.
- Aucune Edge Function n'a été redéployée.
- Aucune fusion, aucun déploiement GitHub Pages et aucune modification de données.
- Aucun candidat, compte, paiement ou dossier artificiel n'a été créé.

Les sept RPC ci-dessous sont absentes du catalogue SQL PRODUCTION consulté, alors que les Edge Functions actives les appellent. Les signatures proposées reprennent exactement les paramètres transmis par les fonctions Edge déployées. Les corps SQL ne sont pas fournis comme migration exécutable dans ce dossier : ils doivent être implémentés après validation des règles métier et vérification des contraintes complètes en TEST.

## 2. Les sept RPC manquantes

### RPC-01 — `public.admin_upsert_course`

Appel Edge : `admin-upsert-course` version 2.

Signature attendue :
```sql
admin_upsert_course(
  p_course_id uuid,
  p_subject text,
  p_formation text,
  p_title text,
  p_description text,
  p_access_level text,
  p_is_published boolean,
  p_sort_order integer,
  p_admin_id uuid
)
```

Comportements obligatoires :
- refuser tout acteur dont le profil n'a pas le rôle `admin` ;
- limiter `p_access_level` à `free`, `partial`, `full` ;
- contrôler les valeurs autorisées de matière et la cohérence des champs ;
- verrouiller le cours lors d'une modification et retourner une erreur explicite si l'identifiant n'existe pas ;
- enregistrer l'acteur et les états avant/après dans le journal d'audit ;
- rendre la modification et l'audit atomiques.

### RPC-02 — `public.admin_upsert_lesson`

Appel Edge : `admin-upsert-lesson` version 2.

Signature attendue :
```sql
admin_upsert_lesson(
  p_lesson_id uuid,
  p_course_id uuid,
  p_title text,
  p_body_md text,
  p_position integer,
  p_access_level text,
  p_is_published boolean,
  p_admin_id uuid
)
```

Comportements obligatoires :
- rôle administrateur contrôlé côté SQL ;
- cours parent existant et verrouillé lors de la vérification ;
- niveau d'accès limité à `free`, `partial`, `full` ;
- ordre positif ou nul ;
- aucune publication d'une leçon rattachée à un cours non publié, sauf règle métier explicitement validée ;
- journalisation atomique des créations et modifications.

Les politiques RLS des cours et leçons doivent continuer à imposer leurs contrôles d'accès indépendamment de l'interface d'administration.

### RPC-03 — `public.admin_upsert_announcement`

Appel Edge : `admin-upsert-announcement` version 2.

Signature attendue :
```sql
admin_upsert_announcement(
  p_announcement_id uuid,
  p_title text,
  p_body text,
  p_audience text,
  p_is_published boolean,
  p_publish_at timestamptz,
  p_expires_at timestamptz,
  p_admin_id uuid
)
```

Comportements obligatoires :
- rôle administrateur contrôlé côté SQL ;
- audience limitée à `all` ou `candidates` ;
- dates cohérentes : expiration strictement postérieure à la publication lorsqu'elle est renseignée ;
- modification d'une annonce inexistante refusée ;
- publication effective seulement lorsque le booléen est vrai et que la fenêtre temporelle est valide ;
- audit atomique des états avant/après.

Attention au schéma constaté : la table `announcements` contient à la fois `content` et `body`, ainsi que `published` et `is_published`. La RPC doit écrire les champs effectivement lus par `public-list-announcements` et l'administration. Une normalisation de ces colonnes doit être décidée séparément ; ne pas supprimer ni renommer de colonne dans cette remédiation sans inventaire des consommateurs.

### RPC-04 — `public.admin_update_diagnostic_request`

Appel Edge : `admin-update-diagnostic-request` version 2, pour les statuts autres que `completed`.

Signature attendue :
```sql
admin_update_diagnostic_request(
  p_diagnostic_request_id uuid,
  p_request_status text,
  p_admin_note text,
  p_admin_id uuid
)
```

Comportements obligatoires :
- rôle administrateur contrôlé côté SQL ;
- transitions autorisées limitées à `received`, `in_review`, `cancelled` ;
- refus de modifier une demande déjà clôturée ;
- note administrative bornée et nettoyée ;
- verrouillage de la demande et audit atomique.

### RPC-05 — `public.admin_complete_diagnostic_with_deliverable`

Appel Edge : `admin-update-diagnostic-request` version 2, pour le statut `completed`.

Signature attendue :
```sql
admin_complete_diagnostic_with_deliverable(
  p_diagnostic_request_id uuid,
  p_deliverable_note text,
  p_admin_id uuid
)
```

Comportements obligatoires :
- rôle administrateur contrôlé côté SQL ;
- verrouillage de la demande ;
- livrable décrit par une note non vide d'au moins cinq caractères ;
- paiement d'Auscultation confirmé ET vérifié requis avant la clôture ;
- vérifier la relation entre le paiement et la demande (notamment `payments.diagnostic_request_id`) et ne pas se fier au seul statut envoyé par le navigateur ;
- remplir `deliverable_status`, `deliverable_note`, `delivered_at`, `delivered_by` et `request_status` selon les valeurs réellement admises par les contraintes ;
- audit atomique.

L'Edge Function transmet actuellement une note et pas de document (`p_document_id` n'est pas concerné par cet endpoint). Ne pas inventer de pièce jointe ou de document de livrable.

### RPC-06 — `public.admin_review_urgent_engine_reservation`

Appel Edge : `admin-review-urgent-engine-reservation` version 2.

Signature attendue :
```sql
admin_review_urgent_engine_reservation(
  p_reservation_id uuid,
  p_decision text,
  p_admin_id uuid
)
```

Comportements obligatoires :
- rôle administrateur contrôlé côté SQL ;
- décision limitée à `approved` ou `rejected` ;
- verrouiller la campagne avant de compter les places afin d'empêcher les attributions concurrentes au-delà de la capacité ;
- campagne active et période d'ouverture valides ;
- réservation encore en attente ; aucune seconde décision silencieuse ;
- capacité maximale configurée respectée, sans dépasser la capacité ;
- numéro de place attribué de manière atomique et unique à l'intérieur de la campagne ;
- audit atomique de la décision et du numéro de place.

La table `urgent_engine_campaigns` expose `capacity`, `is_active`, `starts_at`, `ends_at`. La table `urgent_engine_reservations` expose `eligibility_status`, `reservation_status`, `slot_number`, `reviewed_by` et `reviewed_at`. Les valeurs exactes des contraintes et les règles d'éligibilité doivent être relues dans le schéma TEST avant implémentation.

### RPC-07 — `public.admin_upsert_urgent_engine_campaign`

Appel Edge : `admin-upsert-urgent-engine-campaign` version 2.

Signature attendue :
```sql
admin_upsert_urgent_engine_campaign(
  p_campaign_id uuid,
  p_campaign_code text,
  p_title text,
  p_capacity integer,
  p_is_active boolean,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_admin_id uuid
)
```

Comportements obligatoires :
- rôle administrateur contrôlé côté SQL ;
- code et titre non vides ;
- capacité comprise entre 1 et 15, conformément à la validation de l'Edge Function ;
- fin strictement postérieure au début ;
- lors d'une réduction de capacité, refuser toute valeur inférieure au nombre de places déjà approuvées ;
- verrouiller la campagne lors d'une modification ;
- journaliser atomiquement l'ancien et le nouvel état.

## 3. Garanties d'audit à imposer aux sept RPC

Le journal existant `public.admin_audit_log` comporte notamment `table_name`, `record_id`, `action`, `actor_user_id`, `occurred_at`, `old_data` et `new_data`.

Règles obligatoires :

1. **Même transaction :** l'écriture métier et l'insertion dans `admin_audit_log` doivent être dans la même transaction SQL. Si l'audit échoue, l'opération métier doit être annulée.
2. **Acteur vérifié :** l'Edge Function authentifie la session ; la RPC vérifie à nouveau que `p_admin_id` correspond à un profil ayant `role = 'admin'`. Le paramètre transmis n'est jamais considéré comme une preuve suffisante à lui seul.
3. **Droits SQL :** `SECURITY DEFINER`, `SET search_path = ''`, noms de tables/fonctions qualifiés par leur schéma ; révoquer EXECUTE de `PUBLIC`, `anon` et `authenticated`, puis accorder uniquement à `service_role` pour le modèle d'appel Edge actuel.
4. **Verrouillage :** `SELECT ... FOR UPDATE` sur la ligne modifiée ; verrouillage de la campagne avant le calcul de capacité.
5. **Transitions explicites :** refuser les décisions répétées, les transitions non prévues et les identifiants inexistants.
6. **Données minimales :** ne pas copier dans le journal les justificatifs de paiement, jetons, mots de passe, données d'authentification ou informations personnelles inutiles. Pour les demandes sensibles, journaliser les champs de statut et les références, pas le texte intégral du dossier.
7. **Audit des écritures directes existantes :** les fonctions Edge de vidéos, devoirs, tickets et ajustements qui écrivent actuellement l'audit « au mieux » doivent être migrées vers une transaction SQL atomique ou une RPC. Une réponse de succès ne doit pas être renvoyée si l'écriture d'audit obligatoire a échoué.

Les fonctions `admin_update_candidate_service_request` et `admin_complete_service_request_with_deliverable` déjà présentes sont exécutables par `service_role` et vérifient le profil administrateur. Elles doivent servir de référence de cohérence, sans supposer que les autres RPC sont déjà implémentées.

## 4. Corrections Premium — décision technique à prendre avant migration

### 4.1 Champs de paiement confirmés par le flux de soumission

La fonction active `submit-manual-payment` construit les paiements Premium avec :
- `payment_type = 'coffre_fort'` et `service_code = 'coffre_fort'`, montant 1 000 F CFA ;
- `payment_type = 'guides_premium'` et `service_code = 'guides_premium'`, montant 5 000 F CFA.

Pour ces deux produits, le flux de soumission confirme donc que les deux champs sont cohérents à la création. La liste administrative doit néanmoins exiger `status = 'confirmed'` ET `verified_at IS NOT NULL`, comme la RPC d'attribution. La version actuelle de `admin-list-premium-options` filtre le statut mais ne filtre pas `verified_at` : correction requise.

### 4.2 Ne pas imposer un paiement pour un seul document sans validation métier

La migration initiale ajoute un index unique sur `premium_access.source_payment_id`. Cette règle suppose qu'un paiement ne peut ouvrir qu'un document. Cette hypothèse n'est pas établie et peut être fausse pour un Coffre-fort donnant accès à plusieurs ressources.

**Décision proposée :**
- retirer l'index unique global sur `source_payment_id` du projet de migration ;
- conserver une référence `source_payment_id` non unique par attribution si la traçabilité par paiement est retenue ;
- créer une correspondance explicite entre produit Premium et documents autorisés ;
- lors de l'attribution, verrouiller le paiement et accorder uniquement les documents de cette correspondance ;
- empêcher qu'un paiement d'un candidat attribue des droits à un autre candidat ;
- rendre toutes les attributions issues d'un même paiement idempotentes.

Aucune table de correspondance ne doit être créée avant que la liste des documents associés à `coffre_fort` et `guides_premium` soit validée par la Direction.

### 4.3 Politique de lecture des documents

La politique proposée dans la migration initiale reste la cible, sous réserve de revue SQL :
- documents ordinaires : contrôle `private.candidate_can_access_content_level(access_level)`, qui exige un profil candidat actif, une inscription approuvée et un paiement de scolarité confirmé/vérifié d'au moins 10 000 F CFA (`partial`) ou 20 000 F CFA (`full`) ;
- documents Premium : attribution individuelle active et non expirée ;
- les paiements en attente ou rejetés ne donnent aucun droit ;
- le stockage `ls-premium` demeure privé et protégé par une politique vérifiant l'attribution au document.

Le droit de lire la ligne `documents` et le droit de télécharger l'objet Storage doivent rester alignés. Les deux contrôles doivent être testés séparément.

## 5. Contrôles à effectuer en TEST avant d'écrire les migrations finales

### Tests négatifs obligatoires
- appel de chacune des sept RPC sans session administrateur : refus ;
- rôle candidat ou finance_agent : refus pour ces RPC réservées aux admins ;
- identifiant inexistant : refus explicite ;
- audit indisponible : transaction métier annulée ;
- transition déjà exécutée : conflit, sans seconde écriture ;
- paiement Premium en attente, rejeté ou sans `verified_at` : aucune attribution ;
- paiement Premium d'un autre utilisateur : aucune attribution ;
- document Premium non associé au produit acheté : refus ;
- document non Premium avec accès `partial` sans seuil confirmé : refus ;
- document `full` avec seulement 10 000 F CFA : refus ;
- paiement de scolarité en attente/rejeté : aucun droit ;
- deux décisions concurrentes sur la dernière place Moteur d'urgence : une seule approbation au maximum.

### Tests positifs contrôlés
- cours, leçon et annonce créés puis modifiés par un admin ;
- demande d'Auscultation : passage reçu → en cours → clôturée avec paiement vérifié et livrable ;
- réservation Moteur d'urgence : approbation dans la période, capacité non dépassée et numéro de place unique ;
- accès partiel à 10 000 F CFA et accès complet à 20 000 F CFA, exclusivement à partir de paiements confirmés et vérifiés ;
- produit Premium attribuant exactement l'ensemble des documents de sa correspondance approuvée ;
- chaque opération produit une entrée d'audit avec acteur, action, identifiant et états avant/après.

Aucun faux candidat ou paiement ne doit être créé en PRODUCTION. Les tests en TEST devront utiliser des comptes et données de test identifiés comme tels, sans réutiliser les dossiers réels.

## 6. Points bloquants avant de produire une migration exécutable

- [ ] Valider la liste des documents associés à chaque produit Premium.
- [ ] Décider si un paiement Premium peut ouvrir un ou plusieurs documents.
- [ ] Confirmer les valeurs exactes des statuts et contraintes pour les demandes d'Auscultation et les réservations.
- [ ] Confirmer le comportement attendu lorsqu'une campagne est désactivée ou qu'une capacité est réduite.
- [ ] Vérifier les consommateurs des colonnes `announcements.content`, `body`, `published` et `is_published`.
- [ ] Relire les migrations historiques TEST pour retrouver les contraintes, index et triggers exacts.
- [ ] Implémenter les sept RPC dans une migration séparée, puis tester en TEST.
- [ ] Corriger `admin-list-premium-options` pour filtrer les paiements vérifiés.
- [ ] Revoir les écritures d'audit non atomiques des fonctions Edge existantes.
- [ ] Rejouer les tests négatifs et positifs, puis faire valider les résultats avant toute décision de production.

## 7. Conclusion et état de livraison

Ce dossier fixe les signatures des sept RPC, les contrôles métier attendus, les exigences d'audit et la correction de conception Premium. Il ne prétend pas que les fonctions sont réparées.

État : `SPECIFICATION COMPLÉMENTAIRE AJOUTÉE À LA BRANCHE — AUCUNE MIGRATION EXÉCUTABLE AJOUTÉE — NON TESTÉ EN TEST — NON DÉPLOYÉ — PRODUCTION INCHANGÉE`.


## Mise à jour technique — 27 décembre 2026
La spécification initiale ci-dessus a été transformée en migration SQL complète sur la branche :
- `supabase/migrations/20261227150000_admin_rpcs_audit_hybrid_premium.sql`
- `supabase/migrations/20261227160000_revoke_public_audit_trigger_exec.sql`

La migration 15000 a été appliquée en TEST uniquement. Elle renforce les sept RPC, les transitions de statut, la vérification du solde avant confirmation, le lien des paiements à l'inscription concernée, les droits hybrides 10 000 / 20 000 F CFA, les journaux atomiques et la confidentialité des instantanés d'audit.

La migration utilise deux tables Premium :
- `premium_product_documents` pour le mapping produit → documents ;
- `premium_access_payment_links` pour conserver la traçabilité paiement-document sans imposer une relation un-à-un.

Le mapping est volontairement vide tant que la Direction n'a pas validé quels documents appartiennent au Coffre-fort et aux Guides Premium.

Les contrats de retour historiques ont été préservés : certaines RPC renvoient un booléen en TEST et du JSONB en PRODUCTION. La RPC de validation de paiement est exposée via une façade SECURITY INVOKER et une implémentation privée SECURITY DEFINER.

Résultats TEST :
- 10 contrôles négatifs sur les RPC sensibles : 10/10 refusent un acteur absent ;
- linter sécurité : seul l'avertissement de protection contre les mots de passe compromis subsiste ;
- 0 paiement, 0 mapping Premium, 0 lien Premium et 0 attribution Premium créés.

PRODUCTION :
- aucune migration appliquée ;
- aucune Edge Function redéployée ;
- aucun changement de données ;
- aucune fusion ni publication.

Le présent dossier reste la spécification de référence métier ; la migration 15000 est désormais l'implémentation candidate à valider avant toute application en PRODUCTION.


## Addendum de remédiation — 27 décembre 2026

### RPC supplémentaires et audit atomique
L'inventaire a identifié un huitième RPC manquant en PRODUCTION : `public.admin_upsert_daily_exercise`, appelé par l'Edge Function active `admin-upsert-daily-exercise`. Il est restauré dans la migration candidate `20261227230000_daily_exercise_admin_rpc_catalog.sql`, avec validation de quatre choix, de la réponse, de la matière et audit dans la même transaction.

Cinq écritures Edge auparavant suivies d'un audit REST séparé ont été converties en RPC atomiques :
- `admin_upsert_video` ;
- `admin_upsert_homework` ;
- `admin_return_homework_submission` ;
- `admin_update_support_ticket` ;
- `admin_update_payment_adjustment`.

Les RPC exigent un profil admin, verrouillent les lignes concernées, valident les transitions et écrivent l'audit dans la transaction métier. Les instantanés d'audit évitent de recopier le contenu complet des réponses, des devoirs et des URLs de lecture.

### Authentification e-mail des dossiers historiques
La table historique `candidate_pre_registrations` ne possède pas de champ e-mail. Le rattachement automatique par téléphone est donc retiré : `claim_candidate_pre_registration()` retourne désormais une demande de revue manuelle, sans modifier les dossiers. Le nouveau RPC `admin_link_candidate_pre_registration` exige un compte candidat avec e-mail confirmé, un administrateur et une attestation de vérification. L'Edge Function correspondante est `admin-link-pre-registration`. Aucun dossier historique PRODUCTION n'a été modifié.

### Storage et droits hybrides
La politique Storage commune `documents_storage_read_entitled` aligne la lecture des objets sur les lignes `documents` : niveau hybride pour les documents ordinaires, attribution individuelle active/non expirée pour Premium, accès administrateur conservé. Le rôle `finance_agent` ne reçoit pas implicitement les droits de lecture pédagogique.

### Jetons visiteurs d'exercices
Le RPC `consume_daily_exercise_visitor_token_rate_limit` et la table privée associée limitent les créations de jetons par IP et empreinte IP/agent utilisateur ; les compteurs expirés sont nettoyés après sept jours. Le jeton visiteur est limité à 24 heures. Migration `20261227220000_daily_exercise_visitor_token_rate_limit.sql`.

### Validation TEST mise à jour
Les migrations administratives, Storage, authentification historique et exercices ont été appliquées en TEST uniquement. Dix-sept contrôles négatifs RPC ont refusé un acteur absent. Les 45 sources Edge suivies ont passé `deno check` et `git diff --check` dans GitHub Actions #55. Aucun paiement, compte candidat ou dossier historique artificiel n'a été créé.

Aucune migration n'a été appliquée en PRODUCTION, aucune Edge Function n'a été redéployée et aucune fusion n'a été effectuée.
