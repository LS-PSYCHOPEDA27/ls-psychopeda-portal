# Raccordement TEST / PRODUCTION — complément de compatibilité (28 décembre 2026)

## Périmètre de ce commit
- Branche : `sec-remediation-20261227-prod`
- Aucun changement sur `main`.
- Aucune migration appliquée en PRODUCTION.
- Aucun candidat, paiement, inscription ou document fictif créé.
- Deux fonctions Edge financières adaptées pour lire les rôles depuis `profiles.role` et, lorsque disponible, `profiles.roles`, sans demander une colonne qui peut être absente.
- Migration `20261227260000_align_test_security_compatibility.sql` ajoutée après la séquence officielle jusqu'à `20261227250000`.
- Migration `20261227261000_allow_unlinked_historical_inscriptions.sql` ajoutée pour conserver la possibilité de dossiers historiques dont `inscriptions.user_id` est NULL.

## Ordre de migration consolidé
1. Appliquer les migrations officielles `20261227120000` à `20261227250000` dans l'ordre des versions.
2. Appliquer `20261227260000_align_test_security_compatibility`.
3. Appliquer `20261227261000_allow_unlinked_historical_inscriptions`.
4. Contrôler les privilèges RPC, fonctions d'accès, politiques RLS et nullabilité de `inscriptions.user_id`.
5. Déployer les fonctions Edge compatibles seulement après validation du schéma.

## Vérification TEST
Les migrations complémentaires 27260000 et 27261000 ont été appliquées en TEST.
Contrôles après application :
- `private.has_profile_role`, `private.admin_verify_payment_internal`, `private.candidate_access_level_for_formation`, `private.candidate_can_access_document` et `private.candidate_can_access_content_level` présents.
- `public.admin_verify_payment` : exécution refusée à anon et authenticated, autorisée à service_role.
- `private.candidate_can_access_document` : exécution refusée à anon, autorisée à authenticated.
- `inscriptions.user_id` est nullable.
- Aucun paiement, aucune inscription, aucun cours et aucun document TEST n'a été créé par ces opérations.

## Garde-fous PRODUCTION
La base PRODUCTION est encore au niveau de migration `20261216000809`. Elle n'a pas reçu les migrations 20261227. La migration 27260000 dépend des fonctions et tables établies par les migrations précédentes, notamment le RPC interne de paiement et `candidate_access_level_for_formation`. Ne pas l'appliquer isolément.
Avant le lot PRODUCTION, vérifier chaque migration de base contre le schéma réel et résoudre toute dérive de source ou dépendance. Les migrations doivent être appliquées dans l'ordre, avec contrôle après chaque lot.

## Limites de validation
Aucun paiement ni dossier réel n'existe en PRODUCTION au moment du contrôle. Le parcours complet ne peut donc pas être certifié par une transaction réelle. Après déploiement, valider avec le premier dossier et le premier paiement authentiques, sans créer de données de démonstration.
