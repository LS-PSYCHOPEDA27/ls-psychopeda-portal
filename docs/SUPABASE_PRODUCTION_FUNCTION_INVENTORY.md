# Inventaire des Edge Functions Supabase PRODUCTION

**Projet :** `gsjuduwnqnrpaxrekiwc`  
**Relevé :** 14 décembre 2026 (UTC)  
**Source :** liste des Edge Functions du projet Supabase PRODUCTION et contenu du dépôt officiel sur la branche de réparation.

## Synthèse

- Fonctions déployées en PRODUCTION : **36**
- Fonctions actives : **36**
- Sources déjà suivies dans le dépôt et correspondant à une fonction déployée : **10**
- Fonctions déployées sans source correspondante dans le dépôt : **26**
- Fonctions supplémentaires préparées dans la branche, mais absentes de PRODUCTION : **5**
- Toutes les fonctions actuellement déployées ont `verify_jwt=false` : **confirmé**.

Le workflow proposé conserve explicitement le réglage actuel avec `--no-verify-jwt`. Les fonctions qui nécessitent une authentification doivent donc conserver leur vérification interne de session, de rôle et/ou de secret serveur. Les endpoints publics doivent limiter strictement les données exposées.

## Détail des fonctions actuellement déployées

| Fonction | Version déployée | Statut | verify_jwt | Source dans le dépôt |
|---|---:|---|---|---|
| `activate-candidate-account` | 2 | ACTIVE | false | Non |
| `admin-dashboard-metrics` | 1 | ACTIVE | false | Non |
| `admin-grant-premium-access` | 1 | ACTIVE | false | Non |
| `admin-list-announcements` | 1 | ACTIVE | false | Oui |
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
| `admin-upsert-announcement` | 1 | ACTIVE | false | Oui |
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

## Fonctions préparées dans la branche, non encore déployées

- `daily-exercise-list`
- `daily-exercise-quota`
- `daily-exercise-submit`
- `daily-exercise-correction`
- `public-list-announcements`

## Règles de gouvernance

1. Ne pas ajouter automatiquement les fonctions déployées sans source au workflow de déploiement.
2. Pour chacune des fonctions restantes, récupérer et examiner le code déployé, ses tables/RPC dépendants, ses secrets runtime et ses contrôles d'accès.
3. Vérifier que la version source correspond à la version active avant tout déploiement.
4. Conserver les environnements TEST et PRODUCTION séparés.
5. Ne jamais exporter les valeurs des secrets dans le dépôt ou les journaux.

## Dépendances RPC identifiées

- `public.admin_upsert_announcement` était absente en PRODUCTION alors que la fonction Edge `admin-upsert-announcement` l'appelle. La migration `20261214133430_create_admin_upsert_announcement_rpc.sql` la crée, synchronise les colonnes historiques `content`/`published` avec `body`/`is_published` et journalise les actions `INSERT`/`UPDATE`.
- La RPC `public.admin_upsert_daily_exercise` est créée par la migration `20261214125700_daily_exercise_public_backend.sql` ; son journal d'audit respecte la contrainte réelle `INSERT`/`UPDATE`.

## Séquence de mise en service

1. Fusionner la PR #3 avant la PR #1.
2. Appliquer dans l'ordre les migrations `20261214125700` puis `20261214133430`.
3. Lancer le workflow manuel `deploy-supabase-production` avec l'opération `preflight` (valeur par défaut). Il vérifie l'accès au projet et les noms des secrets e-mail obligatoires sans afficher leurs valeurs ; il ne déploie rien.
4. Vérifier séparément les secrets runtime `SUPABASE_SECRET_KEYS`, `SUPABASE_PUBLISHABLE_KEYS`, `RESEND_API_KEY`, `RESEND_FROM_EMAIL`, le webhook optionnel `WHATSAPP_WEBHOOK_URL` et la clé stable recommandée `DAILY_EXERCISE_HMAC_SECRET`.
5. Après validation, relancer le workflow avec l'opération explicite `deploy` pour les quinze fonctions listées.
6. Fusionner ensuite la PR #1 et appliquer la migration `20261214133500` avant d'ouvrir le formulaire candidat.
7. Vérifier dans Supabase Auth le Site URL, les redirections GitHub Pages, la confirmation e-mail, le SMTP et la protection contre les mots de passe compromis.
8. Effectuer un test de création de compte avec un destinataire de contrôle autorisé ; ne pas créer de compte candidat réel pour un test technique.
9. Publier ensuite les premiers exercices et annonces : les tables PRODUCTION sont actuellement vides.

Le workflow ne lance aucune migration et aucun déploiement automatiquement. Les vingt-six fonctions actives non suivies dans ce dépôt restent hors de cette séquence.

## Notifications WhatsApp et e-mail

La fonction `submit-service-request` conserve la mise en file e-mail comme notification obligatoire et appelle, si configuré, `WHATSAPP_WEBHOOK_URL` en POST JSON. Les deux tâches sont exécutées avec `Promise.allSettled` : le webhook doit utiliser HTTPS, son appel est limité à huit secondes et un échec est journalisé sans bloquer la notification e-mail. Le secret `WHATSAPP_WEBHOOK_URL` est optionnel ; il doit pointer vers le webhook Make/n8n autorisé. Le code transmet l'événement, tandis que le scénario Make/n8n effectue l'envoi WhatsApp Business. Ne jamais publier sa valeur dans le dépôt.

## Conservation des secrets historiques

Ne pas supprimer `SUPABASE_SECRET_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_PUBLISHABLE_KEY` ou `SUPABASE_ANON_KEY` tant que les vingt-six fonctions actives non suivies dans ce dépôt n'ont pas été inventoriées et adaptées. Les quinze fonctions ciblées par ce lot savent lire les bundles actuels avec compatibilité de repli ; cette compatibilité n'est pas présumée pour les autres fonctions.
