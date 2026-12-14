# Inventaire des Edge Functions Supabase PRODUCTION

**Projet :** `gsjuduwnqnrpaxrekiwc`  
**Relevé :** 14 décembre 2026 (UTC)  
**Source :** liste des Edge Functions du projet Supabase PRODUCTION et contenu du dépôt officiel sur la branche de réparation.

## Synthèse

- Fonctions déployées : **36**
- Fonctions actives : **36**
- Sources suivies dans le dépôt officiel sur cette branche : **13**
- Fonctions actives restant à inventorier et à rattacher au dépôt : **28**
- Toutes les fonctions relevées ont `verify_jwt=false` au niveau de la passerelle.

Le workflow de déploiement proposé conserve explicitement ce réglage avec `--no-verify-jwt`. Les fonctions qui nécessitent une authentification doivent donc conserver leur vérification interne de session, de rôle et/ou de secret serveur. Les endpoints publics doivent limiter strictement les données exposées.

## Détail

| Fonction | Version déployée | Statut | verify_jwt | Source dans le dépôt |
|---|---:|---|---|---|
| `activate-candidate-account` | 2 | ACTIVE | false | Non |
| `admin-dashboard-metrics` | 1 | ACTIVE | false | Non |
| `admin-grant-premium-access` | 1 | ACTIVE | false | Non |
| `admin-list-announcements` | 1 | ACTIVE | false | Non |
| `admin-list-courses` | 1 | ACTIVE | false | Non |
| `admin-list-daily-exercises` | 1 | ACTIVE | false | Oui |
| `admin-list-diagnostic-requests` | 1 | ACTIVE | false | Non |
| `admin-list-homework` | 1 | ACTIVE | false | Non |
| `admin-list-inscriptions` | 1 | ACTIVE | false | Non |
| `admin-list-payment-adjustments` | 1 | ACTIVE | false | Non |
| `admin-list-payments` | 1 | ACTIVE | false | Non |
| `admin-list-premium-options` | 1 | ACTIVE | false | Non |
| `admin-list-service-requests` | 3 | ACTIVE | false | Oui |
| `admin-list-support-tickets` | 1 | ACTIVE | false | Non |
| `admin-list-urgent-engine` | 1 | ACTIVE | false | Non |
| `admin-list-videos` | 1 | ACTIVE | false | Non |
| `admin-return-homework` | 1 | ACTIVE | false | Non |
| `admin-review-urgent-engine-reservation` | 1 | ACTIVE | false | Non |
| `admin-update-diagnostic-request` | 1 | ACTIVE | false | Non |
| `admin-update-inscription` | 1 | ACTIVE | false | Non |
| `admin-update-payment-adjustment` | 1 | ACTIVE | false | Non |
| `admin-update-service-request` | 3 | ACTIVE | false | Oui |
| `admin-update-support-ticket` | 1 | ACTIVE | false | Non |
| `admin-upsert-announcement` | 1 | ACTIVE | false | Non |
| `admin-upsert-course` | 1 | ACTIVE | false | Non |
| `admin-upsert-daily-exercise` | 1 | ACTIVE | false | Oui |
| `admin-upsert-homework` | 1 | ACTIVE | false | Non |
| `admin-upsert-lesson` | 1 | ACTIVE | false | Non |
| `admin-upsert-urgent-engine-campaign` | 1 | ACTIVE | false | Non |
| `admin-upsert-video` | 1 | ACTIVE | false | Non |
| `admin-verify-payment` | 1 | ACTIVE | false | Non |
| `candidate-list-service-requests` | 2 | ACTIVE | false | Oui |
| `candidate-portal-api` | 3 | ACTIVE | false | Oui |
| `dispatch-email-notifications` | 4 | ACTIVE | false | Oui |
| `request-candidate-otp` | 2 | ACTIVE | false | Non |
| `submit-service-request` | 5 | ACTIVE | false | Oui |

## Règles de gouvernance

1. Ne pas ajouter automatiquement les fonctions non suivies au workflow de déploiement.
2. Pour chaque fonction restante, récupérer et examiner le code déployé, ses tables/RPC dépendants, ses secrets runtime et ses contrôles d'accès.
3. Vérifier que la version source correspond à la version active avant tout déploiement.
4. Conserver les environnements TEST et PRODUCTION séparés.
5. Ne jamais exporter les valeurs des secrets dans le dépôt ou les journaux.
