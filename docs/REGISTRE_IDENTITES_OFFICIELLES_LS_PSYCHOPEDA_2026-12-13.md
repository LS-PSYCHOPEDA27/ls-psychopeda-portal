# Registre des identités officielles — LS-PSYCHOPEDA

Date de référence : 13 décembre 2026.

## Répartition officielle des adresses

| Adresse | Fonction | Compte candidat ? | Administrateur ? |
|---|---|---:|---:|
| lspsychopeda.contact@gmail.com | Compte institutionnel officiel du site LS-PSYCHOPEDA | Non | Non |
| agnimeladouaikpajb8@gmail.com | Compte du propriétaire du site | Oui | Oui — administrateur principal |

## Règles d'utilisation

- L'adresse institutionnelle identifie la plateforme et reçoit les notifications administratives obligatoires. Elle n'est pas le compte candidat du propriétaire.
- L'adresse du propriétaire est à la fois son compte administrateur principal et son compte candidat.
- Les deux adresses restent les destinataires administratifs des notifications de demandes, selon la configuration validée.
- Ne pas attribuer des droits administrateur au compte institutionnel par simple déduction de son adresse.
- Ne pas supprimer ni désactiver un compte Auth existant sans procédure de migration/révocation et vérification des sessions.

## État observé dans Supabase au 13 décembre 2026

Projet PRODUCTION `gsjuduwnqnrpaxrekiwc` :
- `agnimeladouaikpajb8@gmail.com` existe dans Auth et son profil porte le rôle `admin`. Le registre consigne également sa fonction de candidat.
- `lspsychopeda.contact@gmail.com` n'avait pas de compte Auth lors du contrôle.
- L'enregistrement de ce registre n'a modifié aucun rôle ni droit d'accès existant.

Le registre privé `private.platform_identity_registry` est conservé dans le schéma privé Supabase, RLS activée, privilèges réservés à `service_role`. La présence Auth est un instantané daté et peut évoluer.

## Gouvernance

La vitrine officielle reste en mode préparation jusqu'à la fin de la recette TEST et à la décision explicite d'ouverture.
