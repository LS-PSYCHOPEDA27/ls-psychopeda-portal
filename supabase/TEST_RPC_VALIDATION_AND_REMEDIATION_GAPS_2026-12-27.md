# Validation TEST et corrections des RPC — 2026-12-27

## Périmètre
Projet Supabase TEST : `efwkgksgpcwjcjbzwtia`.

Les contrôles et migrations ci-dessous concernent exclusivement TEST. Aucun candidat, paiement, justificatif, dossier ou compte artificiel n'a été créé. Aucun e-mail n'a été envoyé. PRODUCTION n'a pas été modifiée.

## Migrations appliquées en TEST
1. `admin_rpcs_audit_hybrid_premium_20261227` — version Supabase `20261227023243`.
2. `revoke_public_audit_trigger_exec_20261227` — version Supabase `20261227023333`.
3. `course_catalog_and_inscription_amount_lock_20261227` — version Supabase `20261227023647`.
4. `atomic_admin_content_support_adjustments_20261227` — version Supabase `20261227023851`.
5. `align_document_storage_entitlements_20261227` — version Supabase `20261227024639`.
6. `email_only_pre_registration_admin_link_20261227` — version Supabase `20261227025053`.
7. `profiles_candidate_code_compat_20261227` — version Supabase `20261227025109`.
8. `daily_exercise_admin_rpc_catalog_20261227` — version Supabase `20261227025750`.

Ces migrations ont été préparées dans la branche de remédiation du dépôt officiel. Elles n'ont pas été appliquées à PRODUCTION.

## RPC et garanties vérifiées
Les sept RPC administratives sont présentes et leurs définitions ont été renforcées :
- `admin_upsert_course`
- `admin_upsert_lesson`
- `admin_upsert_announcement`
- `admin_update_diagnostic_request`
- `admin_complete_diagnostic_with_deliverable`
- `admin_review_urgent_engine_reservation`
- `admin_upsert_urgent_engine_campaign`

Corrections principales :
- validation du profil admin dans chaque fonction ;
- verrouillage des lignes modifiées ;
- transitions diagnostiques terminales non réouvrables ;
- clôture Auscultation exigeant paiement confirmé et vérifié, relié à la demande ;
- réservation Moteur d'urgence limitée à une demande en attente et à une place disponible, avec verrouillage de la campagne ;
- journalisation des états avant/après dans la même transaction ;
- conservation de `old_data` lors de la modification d'une campagne ;
- annonce écrite de façon compatible avec les schémas divergents TEST/PRODUCTION (`body/is_published` et `content/published`).

## Paiements, inscription et accès hybride
- La confirmation recontrôle le solde de scolarité au moment de la décision et verrouille l'inscription associée. Deux paiements en attente ne peuvent donc pas dépasser le montant dû au moment de leur confirmation.
- Les paiements d'inscription et de scolarité doivent être liés à l'inscription concernée.
- Les références de paiement non vides sont protégées par un index unique.
- Le motif de rejet est conservé dans `payments.rejection_reason`.
- Le déclencheur existant renseigne `verified_by` et `verified_at` et le journal de paiement est conservé dans la même transaction.
- Les droits `partial` et `full` exigent respectivement au moins 10 000 et 20 000 F CFA de scolarité confirmée et vérifiée, rattachée à une inscription approuvée.
- Les paiements en attente ou rejetés ne contribuent pas aux seuils.

## Dossiers historiques et authentification e-mail
- Le schéma `candidate_pre_registrations` a été ajouté en TEST sans aucune ligne artificielle.
- L'ancien RPC `claim_candidate_pre_registration` ne lit plus le téléphone du JWT et ne lie plus de dossier automatiquement ; il demande une vérification manuelle.
- Le nouveau `admin_link_candidate_pre_registration` exige un compte candidat avec e-mail confirmé, un administrateur, une note de vérification et une liaison unique.
- L'Edge Function `admin-link-pre-registration` est préparée sur la branche, sans déploiement.
- Les champs téléphone historiques ont été retirés de la réponse de la fonction Edge de liste des inscriptions ; celle-ci renvoie désormais les comptes candidats avec e-mail pour permettre une liaison contrôlée.

## Storage des documents
La politique de lecture des objets Storage a été alignée sur la politique des lignes `documents` :
- documents ordinaires : rôle candidat actif et niveau d'accès hybride requis ;
- documents Premium : attribution individuelle active et non expirée requise ;
- accès admin conservé ;
- les anciennes politiques permissives du bucket TEST `premium-documents` et la politique Premium PRODUCTION ont été remplacées par une règle commune adaptée aux noms de buckets des deux environnements.

## Premium : fail-closed
Deux tables ont été créées :
- `premium_product_documents` : catalogue explicite des documents éligibles par produit ;
- `premium_access_payment_links` : registre des liens paiement-document.

Un achat peut ouvrir plusieurs documents si chacun est explicitement associé au produit acheté. Aucun index ne force un paiement à un seul document. Le catalogue est actuellement vide : aucune attribution Premium ne peut être accordée tant que la Direction n'a pas validé le mapping Coffre-fort / Guides Premium.

## Audit et privilèges
- Les instantanés d'audit des paiements, inscriptions, diagnostics et demandes de services ne recopient plus les téléphones, e-mails, justificatifs, jetons ou narratifs complets.
- `write_admin_audit_log()` est désormais une fonction réservée aux triggers : EXECUTE est refusé à `anon` et `authenticated`.
- `admin_verify_payment` est exposée comme fonction `SECURITY INVOKER`; son implémentation `SECURITY DEFINER` est déplacée dans le schéma non exposé `private`.
- Les fonctions sensibles d'inscription et Premium gardent une façade publique `SECURITY INVOKER`, tandis que l'implémentation privée est réservée à `service_role`.
- Les montants `tuition_due` et `registration_fee` sont verrouillés dès qu'une inscription est approuvée ; une correction ultérieure devra passer par une procédure d'ajustement dédiée.
- Les contrats de retour historiques sont préservés : booléen en TEST pour certaines RPC et JSONB en PRODUCTION.

## RPC supplémentaires et audits atomiques
Cinq opérations qui écrivaient auparavant leur audit dans un appel REST séparé utilisent maintenant des RPC transactionnelles :
- `admin_upsert_video` ;
- `admin_upsert_homework` ;
- `admin_return_homework_submission` ;
- `admin_update_support_ticket` ;
- `admin_update_payment_adjustment`.

Le changement métier et son audit sont désormais dans la même transaction. Les instantanés d'audit ne copient pas le corps des devoirs, les URLs de lecture, les réponses de tickets ni les notes complètes de décision. Les transitions de tickets et d'ajustements sont vérifiées sous verrou.

## Tests exécutés sans données artificielles
- Test négatif des dix-sept RPC sensibles : 17/17 ont refusé un acteur absent avec SQLSTATE `42501`.
- GitHub Actions validation statique #15 : `git diff --check` et `deno check` réussis pour les 17 premières Edge Functions.
- GitHub Actions validation statique #55 : `git diff --check` et `deno check` réussis pour les 45 sources Edge suivies (44 fonctions actives et la nouvelle fonction de liaison historique).
- Contrôle des privilèges après migration.
- Contrôle du linter sécurité Supabase après migration : le seul avertissement restant est `auth_leaked_password_protection`.
- Comptages TEST après migration : 0 paiement, 0 inscription approuvée, 0 cours, 0 vidéo, 0 devoir, 0 ticket, 0 ajustement, 0 ligne d'audit, 0 mapping Premium, 0 lien paiement-document Premium, 0 attribution Premium.

Les parcours positifs nécessitant un vrai dossier, un paiement ou une attribution n'ont pas été exécutés : aucune donnée de test ne doit être inventée dans les environnements actifs.

## Écarts de schéma TEST / PRODUCTION identifiés
- `announcements` : colonnes historiques `content/published` en PRODUCTION, absentes en TEST ; la RPC utilise du SQL dynamique pour écrire les deux variantes.
- `admin_verify_payment` : retour JSONB en PRODUCTION, booléen en TEST.
- `admin_update_candidate_inscription` et `admin_grant_premium_access` : retour JSONB en PRODUCTION, booléen en TEST.
- `premium_access.id` : UUID en PRODUCTION, bigint en TEST.

Les façades SQL préservent les contrats de retour propres à chaque environnement.

## État des opérations
- Migration DDL : appliquée en TEST uniquement.
- Edge Functions : aucune redéployée.
- Données : aucune créée ou modifiée.
- PRODUCTION : aucune migration appliquée, aucun déploiement, aucune fusion.
- Mapping Premium : en attente de validation métier.
- Leaked password protection : toujours désactivée sur le forfait Free.
