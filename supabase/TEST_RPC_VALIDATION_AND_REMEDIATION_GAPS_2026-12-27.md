# Validation complémentaire des RPC TEST — 2026-12-27

## Périmètre et méthode
Contrôle en lecture seule du projet Supabase TEST `efwkgksgpcwjcjbzwtia` : contraintes CHECK, colonnes des tables concernées, signatures et définitions des RPC, droits EXECUTE. Aucun enregistrement n'a été créé ou modifié.

## Résultat : les sept RPC existent déjà en TEST
Les sept signatures attendues ont été retrouvées dans `public` :
- `admin_upsert_course(p_course_id uuid, p_subject text, p_formation text, p_title text, p_description text, p_access_level text, p_is_published boolean, p_sort_order integer, p_admin_id uuid)`
- `admin_upsert_lesson(p_lesson_id uuid, p_course_id uuid, p_title text, p_body_md text, p_position integer, p_access_level text, p_is_published boolean, p_admin_id uuid)`
- `admin_upsert_announcement(p_announcement_id uuid, p_title text, p_body text, p_audience text, p_is_published boolean, p_publish_at timestamptz, p_expires_at timestamptz, p_admin_id uuid)`
- `admin_update_diagnostic_request(p_diagnostic_request_id uuid, p_request_status text, p_admin_note text, p_admin_id uuid)`
- `admin_complete_diagnostic_with_deliverable(p_diagnostic_request_id uuid, p_deliverable_note text, p_admin_id uuid)`
- `admin_review_urgent_engine_reservation(p_reservation_id uuid, p_decision text, p_admin_id uuid)`
- `admin_upsert_urgent_engine_campaign(p_campaign_id uuid, p_campaign_code text, p_title text, p_capacity integer, p_is_active boolean, p_starts_at timestamptz, p_ends_at timestamptz, p_admin_id uuid)`

Toutes ces fonctions sont SECURITY DEFINER avec search_path vide. Les privilèges EXECUTE observés sont limités à `postgres` et `service_role` (pas à `anon` ni `authenticated`). Les écritures et les insertions dans `admin_audit_log` observées sont effectuées dans la même transaction SQL.

## Règles de données TEST confirmées
- `announcements` : audience limitée à `all` ou `candidates`; titre 3–180 caractères; corps 3–8000 caractères; expiration strictement après publication.
- `diagnostic_requests` : paiement `pending/confirmed/rejected`; demande `received/in_review/completed/cancelled`; livrable `not_started/in_preparation/ready/delivered`; montant strictement positif. L'e-mail est obligatoire pour les nouvelles lignes via une contrainte NOT VALID.
- `urgent_engine_campaigns` : capacité 1–15; fin après début; mode d'éligibilité `manual_admin_review`.
- `urgent_engine_reservations` : éligibilité `pending/approved/rejected`; réservation `pending/reserved/cancelled/fulfilled`.

## Écarts et corrections à réaliser avant de recopier les RPC en PRODUCTION
1. `admin_grant_premium_access` TEST vérifie le statut confirmé et le service_code, mais ne vérifie pas `verified_at`, ne contrôle pas le couple `payment_type/service_code` ni le montant exact.
2. `admin_update_candidate_inscription` TEST n'exige pas un paiement d'inscription confirmé/vérifié et n'empêche pas explicitement de rouvrir une inscription approuvée.
3. `admin_upsert_urgent_engine_campaign` journalise la nouvelle valeur mais ne conserve pas `old_data` lors d'une mise à jour.
4. `admin_complete_diagnostic_with_deliverable` exige un paiement confirmé et une note d'au moins cinq caractères; il faut vérifier la compatibilité avec la politique de gratuité applicable avant de le recopier.
5. `admin_upsert_course` limite actuellement les matières à `logique`, `sgfp`, `psychopedagogie`, `opaj`, `culture_generale`. Vérifier la taxonomie métier réellement attendue (notamment INFAS, CAFOP et concours directs) avant d'élargir ou de modifier la liste.
6. `admin_review_urgent_engine_reservation` verrouille la réservation et la campagne et alloue un créneau disponible; les scénarios de concurrence et de dépassement de capacité doivent être testés en TEST.
7. `admin_update_diagnostic_request` accepte les statuts CHECK valides mais ne définit pas une matrice de transitions métier stricte. Une transition depuis un état terminal doit être explicitement interdite ou autorisée selon décision métier.

## Premium : limites de preuve
Aucun document marqué `is_premium=true` n'a été trouvé en TEST lors de la lecture. Il est donc impossible de déduire un mapping réel Coffre-fort / Guides Premium vers les documents. Aucun paiement Premium de test n'a été créé. La règle produit → documents et le fait qu'un achat puisse couvrir plusieurs documents restent à faire valider par la Direction; la migration préparée ne doit pas imposer un paiement unique pour un seul document.

## État des opérations
- Lecture TEST : effectuée.
- Création/modification de données TEST : aucune.
- Migration appliquée en TEST : aucune.
- Déploiement Edge Function : aucun.
- Modification Supabase PRODUCTION : aucune.
- Fusion ou publication GitHub Pages : aucune.
- Les corrections Premium récentes sont uniquement sur la branche de remédiation et attendent tests et revue.

## Décision technique
Ne pas copier automatiquement les définitions TEST vers PRODUCTION. Corriger les écarts ci-dessus dans une migration dédiée, puis exécuter des tests négatifs et positifs en TEST avec des fixtures contrôlées non réelles et isolées, sans créer de faux candidats ni de faux paiements dans les environnements actifs. Si des tests nécessitent des données synthétiques, utiliser une base de test isolée et les supprimer dans la même procédure.
