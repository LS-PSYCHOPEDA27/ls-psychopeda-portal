# LS-PSYCHOPEDA — état des remédiations SEC-01 à SEC-06
Date : 27 décembre 2026
Branche : `sec-remediation-20261227-prod`
Périmètre : contrôles Supabase TEST/PRODUCTION, sources GitHub et workflows.

## Résumé exécutif
- La migration de durcissement RPC, paiements, audit, Premium et accès hybride est appliquée en TEST uniquement.
- Les contrôles négatifs des dix RPC sensibles ont réussi (10/10 refus d'un acteur absent).
- Après correction des privilèges du trigger d'audit, le linter sécurité TEST ne conserve qu'un avertissement : protection contre les mots de passe compromis désactivée.
- Aucune migration ni Edge Function n'a été appliquée/déployée en PRODUCTION.
- Aucun candidat, compte, paiement, justificatif, demande ou attribution Premium artificiel n'a été créé.
- Aucun workflow de déploiement n'a été déclenché.

## SEC-01 — Protection contre les mots de passe compromis
**Statut : BLOQUÉ — action de plan requise.**

Constat : le linter Supabase signale `auth_leaked_password_protection` en TEST et PRODUCTION. L'organisation Supabase est sur le forfait Free. La fonction de protection contre les mots de passe compromis nécessite une offre payante supérieure.

Action technique : aucune modification possible sur le forfait actuel. Une montée en gamme implique un coût et ne sera pas effectuée sans accord explicite. Le contrôle reste bloquant avant ouverture publique.

## SEC-02 — Exécution des fonctions SQL sensibles
**Statut : TEST CORRIGÉ — PRODUCTION EN ATTENTE DE MIGRATION.**

Corrections appliquées en TEST :
- les façades publiques `admin_verify_payment`, `admin_update_candidate_inscription` et `admin_grant_premium_access` sont SECURITY INVOKER ;
- leurs implémentations SECURITY DEFINER sont dans le schéma non exposé `private` ;
- les RPC administratives restent limitées à `service_role`, sauf la validation financière qui doit conserver le JWT humain pour `auth.uid()` ;
- `write_admin_audit_log()` est réservée aux triggers et n'est plus exécutable par `anon` ni `authenticated`.

Résultat : le linter TEST ne signale plus de fonction SECURITY DEFINER accessible via l'API publique. En PRODUCTION, le linter signale encore l'ancienne `public.admin_verify_payment` SECURITY DEFINER tant que la migration candidate n'est pas appliquée.

## SEC-03 — Traçabilité des fonctions et CI/CD
**Statut : PARTIEL — garde-fous de déploiement renforcés.**

Constats et actions :
- l'inventaire antérieur de la branche recensait les sources des 44 Edge Functions PRODUCTION ; quatre écarts de snapshots restent à réconcilier ;
- les workflows de déploiement Supabase sont manuels ;
- les workflows de déploiement PRODUCTION ont désormais une condition explicite `github.ref == refs/heads/main`, empêchant leur exécution depuis une branche de remédiation ;
- le workflow financier/administratif préflighte et déploie désormais 39 fonctions explicitement listées, avec des boucles de préflight et de déploiement identiques ; la nouvelle fonction de liaison historique est incluse mais n'est pas déployée ;
- le workflow de fonctions de paiement inclut désormais les sources de liste financière, d'options Premium, d'attribution Premium, de validation d'inscription, de vidéos, de devoirs, de retours pédagogiques, de tickets et d'ajustements ;
- le workflow Pages publie uniquement depuis `main` ;
- le workflow de smoke test production vérifie des réponses HTTP et des contrôles de compilation ; il n'applique pas les migrations SQL et ne remplace pas les tests de transactions ;
- les deux workflows couvrent 42 fonctions actives uniques sur 44 ; les deux fonctions restantes `request-candidate-otp` et `activate-candidate-account` répondent volontairement HTTP 410 et sont retirées du parcours. La fonction nouvelle `admin-link-pre-registration` est incluse dans la liste de déploiement mais n'est pas encore active.

Aucun workflow de déploiement n'a été lancé. Le workflow de validation statique non déployant #39 a réussi : les 45 sources Edge suivies ont passé `deno check` et `git diff --check`.

## SEC-04 — Rôle finance_agent
**Statut : PARTIEL — source corrigée, fonction active à redéployer après validation.**

Constats vérifiés :
- PRODUCTION : 2 profils admin, 2 candidats, 0 finance_agent ;
- TEST : 2 profils admin, 1 candidat, 0 finance_agent ;
- paiements : 0 en PRODUCTION et 0 en TEST ;
- la fonction Edge active `admin-list-payments` en PRODUCTION autorise actuellement seulement le rôle admin ;
- la source de branche autorise admin et finance_agent, sans exposer le téléphone du candidat à l'agent financier ;
- `admin-verify-payment` accepte déjà admin et finance_agent.

La fonction de liste financière a été ajoutée au workflow manuel protégé, mais n'a pas été redéployée. Aucun test réel finance_agent n'est possible sans profil autorisé et paiement réel ; aucun compte artificiel ne sera créé.

## SEC-05 — Durée des sessions et limitation de débit Auth
**Statut : BLOQUÉ — configuration Auth PRODUCTION à modifier.**

Dernier constat de revue : durée de session PRODUCTION configurée à 365 jours et limitation de débit Auth insuffisante/non configurée selon le contrôle antérieur. Ces paramètres relèvent de la configuration Auth du projet, pas d'une migration SQL.

Aucune modification n'a été faite à la durée des sessions Auth PRODUCTION ni à ses limites de connexion. La configuration devra être resserrée dans Supabase Auth, puis vérifiée sur les parcours e-mail, connexion et récupération de session. Les valeurs cibles doivent être décidées avant l'application pour éviter de déconnecter les utilisateurs de manière imprévue.

À distinguer de la session Auth : le jeton visiteur des exercices est maintenant limité à 24 heures dans la source Edge de remédiation, avec quotas IP/appareil ; sa migration de rate limit est appliquée en TEST, mais ni la migration ni l'Edge Function ne sont déployées en PRODUCTION.

## SEC-06 — Authentification e-mail OTP et SMS
**Statut : PARTIEL — alignement PRODUCTION requis.**

Constats antérieurs :
- l'identifiant unique du compte est l'e-mail ;
- l'endpoint SMS historique répond 410 et ne doit plus être utilisé ;
- TEST utilise un code OTP e-mail ;
- PRODUCTION utilise encore un lien e-mail ;
- PRODUCTION contient 7 dossiers prévalidés non liés ; la table historique ne stocke pas d'e-mail et l'ancien RPC de liaison se base sur le téléphone du JWT.

L'alignement PRODUCTION vers le code OTP e-mail et la vérification du modèle de courriel restent à effectuer dans les paramètres/templates Auth. Le branchement automatique par téléphone est retiré de la migration candidate : le RPC historique retourne désormais une demande de vérification manuelle, et un nouvel Edge/RPC admin lie un dossier uniquement après confirmation de l'e-mail du candidat et attestation de vérification par un administrateur. La table TEST a été créée vide ; aucun des sept dossiers PRODUCTION n'a été modifié. Aucun SMS ni e-mail de test n'a été envoyé pendant cette séquence.

## Paiements hybrides et Premium — état complémentaire
- Accès partiel : au moins 10 000 F CFA de scolarité confirmée et vérifiée.
- Accès complet : au moins 20 000 F CFA de scolarité confirmée et vérifiée.
- Le paiement doit être rattaché à une inscription approuvée ; les paiements en attente/rejetés ne comptent pas.
- Le solde est recalculé et verrouillé au moment de la confirmation afin de prévenir le dépassement causé par plusieurs paiements en attente.
- Le registre Premium autorise un paiement à couvrir plusieurs documents, mais uniquement si chaque document est associé explicitement au produit.
- Le mapping Coffre-fort / Guides Premium est vide et attend une validation métier.
- La politique de lecture des documents et des objets Storage non Premium est corrigée en TEST pour appliquer les seuils hybrides ; l'ancienne politique TEST qui permettait la lecture d'un objet Premium lié à n'importe quelle ligne `documents` a été remplacée.
- PRODUCTION conserve encore l'ancienne politique de ligne et l'absence de lecture Storage pour `ls-ressources` tant que les migrations candidates ne sont pas appliquées.

## Migrations et tests
- Migration de durcissement appliquée en TEST : `admin_rpcs_audit_hybrid_premium_20261227` (version Supabase `20261227023243`).
- Révocation d'EXECUTE sur le trigger d'audit appliquée en TEST : `revoke_public_audit_trigger_exec_20261227` (version `20261227023333`).
- Catalogue de matières et verrouillage des montants d'inscription appliqués en TEST : `course_catalog_and_inscription_amount_lock_20261227` (version `20261227023647`).
- Alignement des droits de lecture Storage documents appliqué en TEST : `align_document_storage_entitlements_20261227` (version `20261227024639`).
- Test négatif : 15/15 RPC refusent un acteur absent avec SQLSTATE `42501`.
- Migration TEST supplémentaire : `atomic_admin_content_support_adjustments_20261227` (version `20261227023851`).
- Alignement des politiques Storage documents appliqué en TEST : `align_document_storage_entitlements_20261227` ; lecture des objets désormais soumise au même contrôle hybride/Premium que les lignes `documents`, et rôle candidat exigé.
- Une validation Deno non déployante a été ajoutée. La validation initiale des 17 fonctions liées aux remédiations a réussi (GitHub Actions `#15`, commit `748297bf`). Le workflow a ensuite été élargi à l'ensemble des 45 sources Edge suivies (44 actives + la nouvelle liaison historique) ; exécution GitHub Actions `#55` réussie sur le commit `36cb7d4b`, avec `git diff --check` et les 45 commandes `deno check` validés.
- Les opérations vidéo, devoirs, retours pédagogiques, tickets et ajustements utilisent désormais des RPC transactionnelles ; aucun audit best-effort séparé n'est conservé dans leurs Edge Functions sources.
- Comptages après migration TEST : 0 paiement, 0 document, 0 objet Storage Premium, 0 attribution Premium, 0 cours, 0 vidéo, 0 devoir, 0 ticket, 0 ajustement, 0 ligne d'audit, 0 mapping Premium, 0 lien Premium.
- Linter sécurité TEST : seul `auth_leaked_password_protection` reste.
- PRODUCTION : aucune migration appliquée, aucune fonction redéployée, aucune donnée modifiée.

## Conditions de levée des blocages avant ouverture
1. Décider de la montée en gamme Supabase pour SEC-01.
2. Appliquer et valider la migration candidate en PRODUCTION après revue et validation TEST complète.
3. Réconcilier les quatre divergences de snapshots et couvrir les 44 fonctions dans l'inventaire de déploiement.
4. Préparer un accès finance_agent autorisé et tester le parcours avec une preuve de paiement réelle, sans données artificielles.
5. Réduire et vérifier la durée de session et les limites Auth.
6. Uniformiser les templates d'authentification e-mail OTP et vérifier l'absence de parcours SMS.
7. Valider le mapping exact Coffre-fort / Guides Premium vers les documents.

**État final : TEST_SCHEMA_HARDENED — PRODUCTION_UNCHANGED — NO_DEPLOYMENT — NO_MERGE — OPENING_BLOCKED_PENDING_SEC01_TO_SEC06.**


## Mise à jour complémentaire — RPC, paiements, audit et droits hybrides

### Corrections ajoutées à la branche et appliquées en TEST
- Migration `20261227233000_atomic_payment_verification_audit.sql` : déclencheur BEFORE sur `payments.status` qui renseigne `verified_by` et `verified_at` lors d'une décision, refuse les décisions terminales modifiées ensuite et exige un acteur admin/finance_agent ; déclencheurs AFTER d'audit atomique sur `payments`, `inscriptions`, `diagnostic_requests` et `candidate_service_requests`.
- Migration `20261227240000_unify_verified_hybrid_document_entitlements.sql` : seuils fixes de 10 000 F CFA / 20 000 F CFA ; exigence `status='confirmed'` ET `verified_at IS NOT NULL` pour scolarité et frais d'inscription ; contrôle de la formation, du cours publié et de l'attribution Premium ; remplacement des deux politiques SELECT permissives de `documents` par une politique unifiée et alignement de Storage sur le même contrôle.
- Migration `20261227250000_lockdown_payment_verification_rpc.sql` : la RPC publique `admin_verify_payment` n'est plus exécutable par `authenticated` ni `anon`, uniquement par `service_role`. Le wrapper SQL valide à nouveau le rôle de l'acteur ; l'Edge Function vérifie d'abord la session humaine et le rôle admin/finance_agent, puis appelle la RPC avec la clé serveur. L'identité vérifiée est portée dans le contexte local de la transaction.
- Le nom de la migration d'audit a été décalé à `20261227233000` pour éviter le conflit de version avec le catalogue quotidien déjà nommé `20261227230000`.

### Contrôles TEST après ces changements
- Les trois nouvelles migrations apparaissent dans l'historique TEST (versions Supabase : `20261227125713`, `20261227125800`, `20261227125904`).
- ACL de `public.admin_verify_payment` : `authenticated_exec=false`, `anon_exec=false`, `service_role_exec=true`.
- Huit contrôles négatifs exécutés sur les RPC de cours, leçons, annonces, demandes d'Auscultation, clôture d'Auscultation, réservations Moteur d'urgence, campagnes et validation de paiement : **8/8 refus avec SQLSTATE 42501** pour acteur absent.
- Les déclencheurs d'audit sont présents sur les quatre tables ciblées ; le déclencheur de vérification des paiements est présent.
- Les politiques SELECT de `documents` sont maintenant unifiées ; Storage utilise `private.candidate_can_access_document`.
- Linter TEST : seul avertissement restant `auth_leaked_password_protection` (SEC-01).
- Comptages TEST vérifiés : 0 paiement, 0 document, 0 attribution Premium, 0 mapping Premium et 0 ligne d'audit. Aucun enregistrement artificiel n'a été créé.

### Paiements et transitions — garanties structurelles
- La référence de paiement est déjà protégée par un index unique sur `payments.reference` ; un index partiel supplémentaire ne remplace pas cette contrainte.
- La confirmation de scolarité verrouille l'inscription et recalcule les paiements confirmés/vérifiés avant d'accepter le nouveau montant ; une seconde confirmation concurrente ne peut donc pas dépasser le solde.
- Les transitions de paiement sont limitées à `pending → confirmed` ou `pending → rejected` ; les décisions terminales sont immuables via le nouveau déclencheur.
- Les tests positifs de transaction et les tests de concurrence ne sont pas exécutables sans lignes de paiement/dossiers de test ; ils restent à réaliser dans un environnement TEST isolé autorisé. Aucun faux paiement n'a été créé.

### Réserves restantes
- Le mapping des documents associés à `coffre_fort` et `guides_premium` reste vide : validation métier de la Direction requise.
- La validation GitHub Actions sur le HEAD après les derniers commits n'a pas encore été observée ; les runs connus #39/#55 sont antérieurs à ces modifications. Le workflow de validation existe mais aucun résultat de run récent n'est retourné pour les derniers commits.
- SEC-01 à SEC-06 restent des conditions préalables à l'ouverture ; SEC-01 nécessite notamment une décision de forfait Supabase et SEC-05/SEC-06 des réglages Auth contrôlés.
- Aucune migration ni Edge Function de cette séquence n'a été appliquée/déployée en PRODUCTION. Aucun merge ni déploiement Pages.
