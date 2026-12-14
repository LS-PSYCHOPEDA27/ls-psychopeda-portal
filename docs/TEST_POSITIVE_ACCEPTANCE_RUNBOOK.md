# LS-PSYCHOPEDA — Runbook de recette positive TEST

> Environnement exclusif : Supabase TEST `efwkgksgpcwjcjbzwtia`.
> Ce document n'autorise aucun déploiement PRODUCTION.

## Fonctions livrées

- `submit-diagnostic` — création d'une demande d'Auscultation à 1 000 F CFA.
- `submit-manual-payment` — déclaration d'un paiement manuel, justificatif privé obligatoire, statut initial `pending`.

Sources maintenues dans cette branche :
`test/supabase-payment-edge-functions`.

## Pré-requis d'exécution

Utiliser un compte candidat TEST réel dont l'adresse e-mail est confirmée et dont le profil porte `role = candidate`. Ne jamais utiliser un compte de production. Préparer une preuve de paiement fictive clairement marquée « TEST — SANS VALEUR », sans données bancaires réelles.

Variables locales (ne pas les committer) :

```sh
export SUPABASE_URL="https://efwkgksgpcwjcjbzwtia.supabase.co"
export SUPABASE_PUBLISHABLE_KEY="VOTRE_CLE_PUBLIQUE_TEST"
export CANDIDATE_ACCESS_TOKEN="JETON_DE_SESSION_DU_COMPTE_TEST"
export TEST_USER_ID="UUID_DU_CANDIDAT_TEST"
export PROOF_FILE="./preuve-test.png"
export PROOF_NAME="$(uuidgen).png"
```

Le jeton d'accès est récupéré depuis la session authentifiée du compte TEST. Ne jamais le placer dans GitHub, un ticket ou un journal.

## 1. Créer l'Auscultation

```sh
curl -i "$SUPABASE_URL/functions/v1/submit-diagnostic" \
  -X POST \
  -H "Origin: https://ls-psychopeda27.github.io" \
  -H "apikey: $SUPABASE_PUBLISHABLE_KEY" \
  -H "Authorization: Bearer $CANDIDATE_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  --data '{
    "full_name":"Candidat TEST",
    "diploma":"BAC",
    "target_exam":"Concours TEST",
    "priority":"Logique et psychopédagogie",
    "details":"Demande de recette technique TEST",
    "lead_source":"SITE_WEB"
  }'
```

Résultat attendu : HTTP 201, `ok=true`, montant 1000 et `payment_status=pending`. Conserver `diagnostic_request_id` et `reference` dans les notes locales de recette.

## 2. Déposer une preuve dans le bucket privé TEST

Le bucket par défaut TEST est `payment-proofs` (sauf surcharge explicite `PAYMENT_PROOF_BUCKET`). Le chemin doit être dans le dossier UUID du candidat et le nom doit être un UUID avec extension PDF/PNG/JPG/JPEG.

```sh
curl -i "$SUPABASE_URL/storage/v1/object/payment-proofs/$TEST_USER_ID/$PROOF_NAME" \
  -X POST \
  -H "apikey: $SUPABASE_PUBLISHABLE_KEY" \
  -H "Authorization: Bearer $CANDIDATE_ACCESS_TOKEN" \
  -H "Content-Type: image/png" \
  -H "x-upsert: false" \
  --data-binary "@$PROOF_FILE"
```

Le téléversement doit être autorisé par les politiques Storage TEST et le fichier doit rester privé. En cas d'échec, arrêter la recette : ne pas contourner les règles RLS/Storage.

## 3. Déclarer le paiement

Remplacer `DIAGNOSTIC_UUID` par l'identifiant renvoyé à l'étape 1. Utiliser une référence de test unique.

```sh
curl -i "$SUPABASE_URL/functions/v1/submit-manual-payment" \
  -X POST \
  -H "Origin: https://ls-psychopeda27.github.io" \
  -H "apikey: $SUPABASE_PUBLISHABLE_KEY" \
  -H "Authorization: Bearer $CANDIDATE_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  --data "{
    \"service_code\":\"auscultation\",
    \"amount\":1000,
    \"method\":\"manual\",
    \"reference\":\"TEST-$(date +%s)\",
    \"proof_path\":\"$TEST_USER_ID/$PROOF_NAME\",
    \"diagnostic_request_id\":\"DIAGNOSTIC_UUID\"
  }"
```

Résultat attendu : HTTP 201, paiement `status=pending`. Aucun accès ne doit être débloqué. Une seconde soumission avec la même référence doit être refusée ou reconnue comme déjà en attente, sans créer un doublon.

## 4. Validation administrative

Dans l'interface d'administration connectée au projet TEST uniquement :
- retrouver le paiement TEST par sa référence ;
- vérifier le candidat, le montant, le service et la preuve ;
- approuver explicitement le paiement par le mécanisme administratif existant ;
- vérifier que le dossier Auscultation reflète l'état attendu après approbation.

Ne pas exécuter de mise à jour SQL directe pour simuler une validation administrative. La validation doit passer par le parcours d'administration réel afin de tester ses contrôles et ses effets.

## 5. Critères d'acceptation

- Avant validation : paiement en attente ; aucune activation d'accès payant.
- Après validation administrative : statut confirmé et dossier mis à jour conformément au workflow existant.
- La preuve reste privée ; un autre candidat ne peut pas la lire.
- Le compte candidat ne peut consulter/modifier que ses propres demandes et paiements.
- Les journaux ne contiennent ni jeton, ni clé secrète, ni contenu de preuve.

## 6. Préparation PRODUCTION — verrouillée

Après réussite documentée de toute la recette TEST et autorisation explicite :
1. ouvrir une revue de code vers `main` ;
2. contrôler le diff et les secrets d'environnement PRODUCTION ;
3. déployer uniquement ces deux fonctions sur le projet `gsjuduwnqnrpaxrekiwc` ;
4. exécuter les tests de démarrage et de sécurité non destructifs ;
5. ouvrir les inscriptions uniquement sur décision du responsable.

**Interdictions :** ne jamais réutiliser le jeton, le bucket, les données, les preuves ou les secrets TEST en PRODUCTION ; ne jamais déployer les 36 fonctions en bloc.
