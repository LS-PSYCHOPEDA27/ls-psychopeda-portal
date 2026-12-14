# Inventaire des Edge Functions Supabase PRODUCTION

**Projet :** `gsjuduwnqnrpaxrekiwc`  
**Relevé :** 14 décembre 2026 (UTC)  
**Source :** liste des Edge Functions du projet Supabase PRODUCTION et sources récupérées depuis les versions déployées.

## Synthèse

- Fonctions déployées : **36**
- Fonctions actives : **36**
- Sources correspondantes archivées dans le dépôt sur cette branche : **41**
- Fonctions actuellement déployées sans source correspondante : **0**
- Fonctions incluses dans l'allowlist de déploiement manuel : **13**
- Fonctions déjà déployées parmi cette allowlist : **8**
- Fonctions de l'allowlist préparées mais pas encore déployées : **5**
- Toutes les fonctions actuellement déployées ont `verify_jwt=false` : **confirmé**.

## Détail des fonctions actuellement déployées

| Fonction | Version déployée | Statut | verify_jwt | Source archivée | Allowlist de déploiement |
|---|---:|---|---|---|---|
| `activate-candidate-account` | 2 | ACTIVE | false | Oui | Non |
| `admin-dashboard-metrics` | 1 | ACTIVE | false | Oui | Non |
| `admin-grant-premium-access` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-announcements` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-courses` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-daily-exercises` | 1 | ACTIVE | false | Oui | Oui |
| `admin-list-diagnostic-requests` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-homework` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-inscriptions` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-payment-adjustments` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-payments` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-premium-options` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-service-requests` | 3 | ACTIVE | false | Oui | Oui |
| `admin-list-support-tickets` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-urgent-engine` | 1 | ACTIVE | false | Oui | Non |
| `admin-list-videos` | 1 | ACTIVE | false | Oui | Non |
| `admin-return-homework` | 1 | ACTIVE | false | Oui | Non |
| `admin-review-urgent-engine-reservation` | 1 | ACTIVE | false | Oui | Non |
| `admin-update-diagnostic-request` | 1 | ACTIVE | false | Oui | Non |
| `admin-update-inscription` | 1 | ACTIVE | false | Oui | Non |
| `admin-update-payment-adjustment` | 1 | ACTIVE | false | Oui | Non |
| `admin-update-service-request` | 3 | ACTIVE | false | Oui | Oui |
| `admin-update-support-ticket` | 1 | ACTIVE | false | Oui | Non |
| `admin-upsert-announcement` | 1 | ACTIVE | false | Oui | Non |
| `admin-upsert-course` | 1 | ACTIVE | false | Oui | Non |
| `admin-upsert-daily-exercise` | 1 | ACTIVE | false | Oui | Oui |
| `admin-upsert-homework` | 1 | ACTIVE | false | Oui | Non |
| `admin-upsert-lesson` | 1 | ACTIVE | false | Oui | Non |
| `admin-upsert-urgent-engine-campaign` | 1 | ACTIVE | false | Oui | Non |
| `admin-upsert-video` | 1 | ACTIVE | false | Oui | Non |
| `admin-verify-payment` | 1 | ACTIVE | false | Oui | Non |
| `candidate-list-service-requests` | 2 | ACTIVE | false | Oui | Oui |
| `candidate-portal-api` | 3 | ACTIVE | false | Oui | Oui |
| `dispatch-email-notifications` | 4 | ACTIVE | false | Oui | Oui |
| `request-candidate-otp` | 2 | ACTIVE | false | Oui | Non |
| `submit-service-request` | 5 | ACTIVE | false | Oui | Oui |

## Fonctions préparées dans la branche, non encore déployées

- `daily-exercise-list`
- `daily-exercise-quota`
- `daily-exercise-submit`
- `daily-exercise-correction`
- `public-list-announcements`

## Fonctions archivées mais exclues de l'allowlist

Les sources des fonctions non listées dans l'allowlist sont conservées pour audit et traçabilité. Elles ne doivent pas être déployées automatiquement tant que leurs dépendances, secrets runtime, règles d'accès et usages dans l'interface n'ont pas été examinés.

Les fonctions `request-candidate-otp` et `activate-candidate-account` sont des anciens points d'entrée OTP retirés, conservés ici comme instantanés de la version déployée ; ne pas les réactiver.

## Règles de gouvernance

1. L'allowlist de déploiement reste explicite ; la présence d'un fichier source ne vaut pas autorisation de déploiement.
2. Avant d'ajouter une fonction à l'allowlist, comparer son code, sa version active, ses tables/RPC, ses secrets et ses contrôles d'accès.
3. Conserver TEST et PRODUCTION séparés.
4. Ne jamais exporter les valeurs des secrets dans le dépôt ou les journaux.
