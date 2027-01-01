# Revue PRODUCTION — inscriptions, demandes de services et droits d'accès
Date : 2026-12-27
Branche de travail : `sec-remediation-20261227-prod`

## Périmètre et précautions
- Analyse en lecture seule de Supabase PRODUCTION et du code Edge Functions déployé.
- Aucun changement appliqué à Supabase PRODUCTION.
- Aucun paiement, candidat, compte ou dossier créé.
- Aucun e-mail envoyé.
- Les corrections ci-dessous sont des propositions versionnées dans cette branche uniquement.

## Règle métier impérative — paiement hybride
- 10 000 F CFA de scolarité confirmée et vérifiée : accès partiel.
- 20 000 F CFA de scolarité confirmée et vérifiée : accès complet.
- Les paiements en attente ou rejetés ne contribuent jamais aux seuils.
- Une inscription approuvée reste une condition nécessaire pour les contenus de cours payants.

## Constats vérifiés

### I-01 — RPC de validation d'inscription absente en production
La fonction Edge `admin-update-inscription` version 2 appelle `public.admin_update_candidate_inscription`.
Cette fonction SQL n'existe pas dans le catalogue PostgreSQL PRODUCTION au moment de la revue. L'appel aboutit donc à une erreur de RPC et le parcours de validation ne peut pas être considéré opérationnel.

**Préparation sur la branche :**
- création d'une migration ajoutant la RPC manquante ;
- contrôle du rôle administrateur ;
- verrouillage de la ligne d'inscription ;
- contrôle du paiement d'inscription confirmé et vérifié avant approbation ;
- interdiction de rouvrir une inscription déjà approuvée ;
- journalisation de la décision ;
- exécution réservée à `service_role`.

### I-02 — RPC d'attribution Premium absente en production
La fonction Edge `admin-grant-premium-access` version 2 appelle `public.admin_grant_premium_access`.
Cette fonction SQL n'existe pas dans le catalogue PostgreSQL PRODUCTION au moment de la revue. L'attribution Premium ne peut donc pas être déclarée opérationnelle.

**Préparation sur la branche :**
- ajout d'une RPC administrative contrôlée ;
- vérification du paiement confirmé et vérifié ;
- contrôle du type et du montant du paiement (`coffre_fort` : 1 000 F CFA ; `guides_premium` : 5 000 F CFA) ;
- vérification que le document cible est Premium ;
- correspondance explicite produit Premium → documents via `premium_product_documents` ;
- registre `premium_access_payment_links` autorisant un paiement à couvrir plusieurs documents explicitement mappés ;
- refus de toute attribution si le document n'est pas autorisé pour le produit payé ;
- journalisation atomique de l'attribution ;
- exécution réservée à `service_role`.

**Réserve métier :** le lien exact entre les produits Premium et les documents éligibles doit être confirmé avant application. La migration n'est pas appliquée.

### I-03 — Source de la liste des inscriptions désynchronisée
La source de branche de `admin-list-inscriptions` ne contenait pas les préinscriptions alors que la fonction déployée les retourne. La source de branche a été alignée sur le code déployé, sans modification de la fonction active.

### S-01 — Gestion administrative des demandes de services
Les RPC `admin_update_candidate_service_request` et `admin_complete_service_request_with_deliverable` existent en production. Leur exécution est limitée à `service_role`, et les fonctions vérifient que l'identifiant transmis correspond à un profil administrateur.

La clôture avec livrable :
- verrouille la demande ;
- exige un paiement confirmé, sauf réservation gratuite Moteur d'urgence valide ;
- exige une description de livrable ou un document ;
- journalise la clôture.

La fonction Edge transmet actuellement `p_document_id = null) et exige donc une note de livrable d'au moins cinq caractères. Le comportement est cohérent avec ce parcours.

### S-02 — Points de fiabilité du formulaire public
`submit-service-request` est un formulaire public de demande de service, distinct d'une validation d'inscription ou d'un paiement. Il valide les champs, applique une limitation et place une notification en file.

Deux risques restent à traiter :
- la limitation par adresse utilise `x-forwarded-for`, en-tête potentiellement fourni ou modifié par le client ;
- si l'enregistrement de la demande réussit mais que la mise en file de l'e-mail échoue, l'API retourne une erreur alors que la demande existe déjà. Une nouvelle tentative du visiteur peut créer un doublon.

Aucune modification de ce parcours n'a été faite dans cette séquence.

### A-01 — Contrôle hybride des cours et leçons
La fonction `private.candidate_can_access_content_level` applique bien :
- candidat avec profil actif ;
- inscription approuvée ;
- somme des paiements de scolarité confirmés et vérifiés d'au moins 10 000 F CFA pour le niveau `partial` ;
- au moins 20 000 F CFA pour le niveau `full`.

Les politiques RLS de `courses` et `lessons` utilisent ce contrôle. Les paiements en attente ou rejetés sont exclus.

### A-02 — Documents non Premium : politique trop permissive
La politique PRODUCTION `documents_read_entitled_admin` autorisait un candidat avec profil actif à lire tout document non Premium sans appliquer le niveau `access_level`, ni exiger l'inscription approuvée ou le seuil de scolarité correspondant.

**Préparation sur la branche :** la migration remplace cette politique afin que les documents non Premium appliquent le contrôle hybride `candidate_can_access_content_level(access_level)). Les documents Premium restent soumis à une attribution Premium individuelle active, pour ne pas confondre l'achat d'un guide/coffre avec le paiement de scolarité.

### A-03 — Modification du profil par le candidat
Les privilèges de colonnes consultés montrent que `authenticated` ne peut modifier sur `profiles` que `concours`, `display_name` et `phone`. Les colonnes `role` et `access_mode` ne sont pas modifiables par le candidat via les privilèges SQL constatés. Aucun chemin d'auto-attribution de rôle ou de mode d'accès n'a été établi dans cette revue.

La RPC `set_candidate_access_mode` exige le rôle administrateur et son exécution est limitée à `service_role`. Aucun endpoint Edge dédié à cette opération n'a été identifié dans l'inventaire consulté ; l'interface d'administration doit être vérifiée avant d'en ajouter un.

### A-04 — Ancienne récupération des préinscriptions par téléphone
La RPC `claim_candidate_pre_registration` s'appuie encore sur le numéro de téléphone vérifié dans le JWT. Son exécution est limitée à `service_role`. Cela ne correspond pas au parcours d'inscription actuel fondé sur l'e-mail. Aucun remplacement n'a été déployé ni préparé ici, car il faut d'abord confirmer le parcours de récupération des dossiers historiques sans risque de rattachement abusif.

## Fichiers préparés dans cette branche
- `supabase/migrations/20261227120000_restore_inscription_and_premium_admin_rpcs.sql` (désormais migration historique sans opération) ;
- `supabase/migrations/20261227150000_admin_rpcs_audit_hybrid_premium.sql` (migration complète et renforcée) ;
- `supabase/migrations/20261227160000_revoke_public_audit_trigger_exec.sql` ;
- `supabase/migrations/20261227170000_course_catalog_and_inscription_amount_lock.sql` ;
- `supabase/migrations/20261227180000_atomic_admin_content_support_adjustments.sql` ;
- `supabase/migrations/20261227190000_align_document_storage_entitlements.sql` ;
- `supabase/functions/admin-list-inscriptions/index.ts`
- `supabase/functions/admin-update-inscription/index.ts`
- `supabase/functions/admin-grant-premium-access/index.ts`
- `supabase/functions/admin-list-premium-options/index.ts`
- `supabase/functions/admin-list-payments/index.ts`

## À faire avant toute application
1. Revoir la migration SQL et vérifier les montants et produits Premium avec la règle commerciale officielle.
2. Vérifier les documents Premium qui doivent être liés à chaque type de paiement.
3. Vérifier les appels de l'interface administrative aux fonctions d'accès.
4. Revoir le formulaire public de demande de service : IP de confiance, idempotence et traitement des échecs de notification.
5. Tester en environnement TEST les transitions d'inscription, l'attribution Premium, les seuils 10 000 / 20 000 F CFA et les refus d'accès.
6. Ne pas appliquer la migration en PRODUCTION avant validation et autorisation distincte.

## Mise à jour du 27 décembre 2026
- Les migrations `20261227150000_admin_rpcs_audit_hybrid_premium.sql`, `20261227170000_course_catalog_and_inscription_amount_lock.sql` et `20261227180000_atomic_admin_content_support_adjustments.sql` ont été appliquées en TEST uniquement et ont passé 15 contrôles négatifs sans créer de données.
- Les opérations vidéos, devoirs, retours pédagogiques, tickets et ajustements ont été converties en RPC atomiques dans les sources Edge de la branche.
- La lecture des objets Storage est maintenant alignée sur les droits des lignes documents : accès hybride pour les documents ordinaires, attribution active pour Premium, admin conservé.
- Le RPC `admin_upsert_daily_exercise`, absent de PRODUCTION malgré son appel par l'Edge Function active, est restauré dans une migration candidate ; les matières CAFOP/INFAS sont admises. En TEST, la politique permissive de `premium-documents` a été remplacée ; en PRODUCTION, la politique manquante sur `ls-ressources` sera créée par la migration candidate.
- Le linter de sécurité TEST ne signale plus de fonction SECURITY DEFINER publique ; seul l'avertissement de protection contre les mots de passe compromis reste actif.
- Le catalogue Premium reste vide jusqu'à validation du mapping des documents.
- Les sources Edge de liste des paiements, options Premium, attribution Premium et validation d'inscription sont préparées sur la branche ; elles ne sont pas redéployées.
- Les migrations et Edge Functions PRODUCTION restent inchangées.

## État
`TEST_SCHEMA_HARDENED — PRODUCTION_NOT_APPLIED — NO_EDGE_REDEPLOY — NO_MERGE`
