# Divergences source GitHub / code déployé — PRODUCTION

Instantané du 27 décembre 2026. Cette note accompagne la branche `sec-remediation-20261227-prod` et ne constitue pas une autorisation de déploiement.

| Fonction | Code GitHub sur `main` | Code réellement déployé | Conséquence à examiner |
|---|---|---|---|
| `admin-list-inscriptions` | Liste les inscriptions et enrichit les profils. | Ajoute aussi les préinscriptions à la réponse, avec les données de validation et d'avancement. | Le tableau administratif de production reçoit des dossiers supplémentaires qui ne figurent pas dans la source `main`. |
| `dispatch-email-notifications` | Exige `Authorization: Bearer <clé>` pour l'appel interne. | Accepte la clé secrète moderne dans `apikey` sans envoi de la clé comme Bearer ; conserve le mode Bearer pour l'ancienne clé. | La source déployée est compatible avec les clés `sb_secret_`; la source `main` est obsolète pour cette configuration. |
| `submit-manual-payment` | N'inclut pas le nettoyage des justificatifs orphelins dans la version suivie. | Ajoute le nettoyage d'un justificatif non rattaché si l'enregistrement échoue, vérifie l'existence du fichier, conserve la limitation de débit et garde l'envoi automatique désactivé dans le code déployé. | La version déployée contient des protections absentes de la source suivie. Son remplacement par `main` ferait perdre ces protections. |
| `submit-service-request` | Force le mode sans envoi par une constante `false`. | Lit `EMAIL_DISPATCH_ENABLED` dans l'environnement et n'appelle le répartiteur que si la valeur vaut `true`. | La configuration réelle de cette variable n'a pas pu être lue ; ne pas supposer que les e-mails sont activés ou désactivés. |

Les quatre versions déployées ont été conservées sous `supabase/deployed-snapshots/2026-12-27/functions/`. Les fichiers de `supabase/functions/` sur `main` n'ont pas été écrasés.

**Règle de suite :** réconcilier chaque divergence, examiner les appels, les variables d'environnement et les tests, puis seulement préparer un éventuel changement de production. Aucun redéploiement n'a été effectué.
