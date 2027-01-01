# Production / TEST reconciliation — 2026-12-29

## Current state

- TEST project: `efwkgksgpcwjcjbzwtia` — 81 registered migrations.
- PRODUCTION project: `gsjuduwnqnrpaxrekiwc` — 45 registered migrations after the 2026-12-29 security remediations.
- Raw count difference: 36. The earlier 42-count difference is no longer current.
- The histories are not a simple linear sequence: only two migration names matched before the four production security migrations were recorded; PRODUCTION also contains legacy compatibility migrations that TEST does not.

## Reconciliation rule

Do not replay all TEST migrations into PRODUCTION and do not mark migrations as applied solely to make counts match. Compare schema objects, dependencies, RLS policies, RPC definitions and Edge Function contracts. Apply forward-only compatibility migrations after checking every referenced table and column. Preserve existing candidates, inscriptions, payments and historical dossiers.

## Applied in PRODUCTION on 2026-12-29

1. `20261229093253_secure_financial_rpc_service_only_server_actor_20261229`
2. `20261229093329_install_atomic_payment_verifier_internal_20261229`
3. `20261229093412_restrict_finance_review_pending_and_rpc_only_20261229`
4. `20261229093454_minimize_sensitive_admin_audit_payloads_20261229`
5. `20261229093733_align_verified_hybrid_course_document_entitlements_20261229`
6. `20261229093858_prepare_unique_payment_refs_and_premium_entitlement_ledger_20261229`

The payment verification Edge Function was also updated to version 4. The RPC is callable only by `service_role`; direct execution by `anon` and `authenticated` is revoked. Finance review is restricted to pending payments and pending proof files. Direct table UPDATE for authenticated users is disabled; payment decisions must pass through the guarded RPC. Course and document entitlements now count only verified tuition linked to the same approved inscription; document rows and private storage reads share the same access predicate. Nonblank payment references now have a unique index; the Premium product-document mapping and payment-link ledger tables are created with service-role-only access, but remain unseeded pending confirmation of the catalogue.

## Outstanding schema differences observed

TEST has 340 public-table columns and PRODUCTION has 352. Differences include TEST-only multi-role profile support, premium document-payment mapping tables, selected attribution and support-ticket fields; PRODUCTION also retains legacy fields and homologation tables. These are not all prerequisites for the current payment path and must be migrated feature-by-feature.

## Deployment boundary

Only Edge Functions whose schema and runtime dependencies have been verified may be deployed. The remaining TEST-only functions are not bulk-deployed. The PRODUCTION payments table currently contains no payment rows, so a real payment confirmation/rejection scenario cannot be exercised yet. No candidate, payment, inscription or content rows were fabricated or migrated by this reconciliation.


## Tests finaux réalisés — 29 décembre 2026

- RPC financière : smoke test SQL non-mutatif réussi avec un identifiant de paiement inexistant; l'administrateur autorisé passe le contrôle d'identité/role puis reçoit `payment_not_found`; un profil candidat est refusé.
- Privilèges RPC : `anon=false`, `authenticated=false`, `service_role=true`.
- Paiements : aucune ligne en PRODUCTION au moment du contrôle; aucune transaction réelle n'a donc été confirmée ou rejetée pour tester les transitions métier.
- Écriture directe sur `payments` : UPDATE et INSERT non accordés à `authenticated`; UPDATE accordé à `service_role`.
- RLS des accès : fonctions d'accès aux cours et documents exécutables par `authenticated`, jamais par `anon`; stockage privé des documents relié au même contrôle d'accès.
- Index unique de référence : présent. Tables de correspondance Premium : RLS activé et droits réservés à `service_role`; aucun document n'a été associé automatiquement.
- Rôles PRODUCTION : deux profils admin et deux profils candidate; aucun profil `finance_agent` n'est actuellement configuré. Les droits dédiés d'un agent financier ne peuvent donc pas être validés avec un compte réel.
- Supabase Security Advisor : aucun problème critique détecté; un avertissement reste ouvert, la protection contre les mots de passe compromis étant désactivée.
- Supabase Health Advisor : aucun problème détecté.
- Edge Function `admin-verify-payment` : version 4 active. Les autres fonctions de paiement déjà actives n'ont pas été remplacées sans validation de leurs dépendances.
- GitHub Actions : le contrôle statique de la branche est relancé après l'ajout des migrations; son résultat final doit être confirmé avant fusion.
