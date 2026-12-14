# Déploiement PRODUCTION — moteur des exercices quotidiens

Ce lot reprend les quatre Edge Functions validées dans Supabase TEST et la migration SQL qui porte leur stockage privé vers PRODUCTION.

## Ordre de mise en service
1. Vérifier que le projet PRODUCTION possède les secrets serveur déjà utilisés par les autres fonctions : `SUPABASE_URL`, `SUPABASE_SECRET_KEY` (ou `SUPABASE_SERVICE_ROLE_KEY`) et `SUPABASE_PUBLISHABLE_KEY` (ou `SUPABASE_ANON_KEY`).
2. Ajouter/valider côté Supabase PRODUCTION les deux secrets propres au module : `DAILY_EXERCISE_HMAC_SECRET` (au moins 32 caractères aléatoires) et `DAILY_EXERCISE_CORRECTION_DELAY_MINUTES` (entier de 180 à 10080 (minimum 3 heures)). Ne jamais mettre leurs valeurs dans GitHub.
3. Appliquer une seule fois la migration `20261214130000_production_daily_exercise_engine.sql`.
4. Déployer les quatre fonctions avec `verify_jwt=false` : elles valident elles-mêmes le JWT, l'e-mail confirmé et le profil candidat actif.
5. Vérifier la lecture des exercices, le quota, la soumission, l'idempotence et la correction différée avec un compte de contrôle explicitement autorisé. Ne pas consommer d'essais d'un vrai candidat.
6. Vérifier que les exercices publiés sont bien présents dans `public.daily_exercises`.

## Compatibilité
- La migration ajoute les objets privés attendus par les fonctions TEST.
- Elle ne supprime ni ne convertit l'ancienne table PRODUCTION `public.daily_exercise_attempts`.
- Les tables privées ne sont pas exposées aux rôles navigateur; seules les fonctions serveur peuvent y accéder.
- Le front-end transmet désormais le jeton de session à `daily-exercise-list`, qui exige déjà une session confirmée.

## Limite de validation
Les outils connectés ne permettent pas de lire la présence/valeur des secrets Supabase. La présence des deux secrets propres au module doit donc être confirmée dans le tableau de bord Supabase avant le déploiement des fonctions.
