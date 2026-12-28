# Master Staging migration inventory — 2026-12-28 (185 source / 180 applied)

## Current source/remote reconciliation

| Item | Count |
|---|---:|
| Canonical source migrations | 185 |
| Remote Staging applied | 180 |
| Expected pending source-only migrations | 5 |
| Remote-only history rows | 0 |

Exact pending set expected by the workflow:

1. `20261129170000_catalog_publication_active_product_guard.sql`
2. `20261223160000_reseller_payment_lifecycle_settlement_finance.sql`
3. `20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql`
4. `20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql`
5. `20261228120000_procurement_supplier_settlement_verified_evidence.sql`

The Cashier Owner verification behavior is already implemented in applied migration `20261221142819_cashier_access_invoker_auth_admin_confirmation.sql`. Its no-op path writes `tenant_membership_cashier_access_verified` with `verification_only=true` and returns `verified=true`. The acceptance failure was caused by the workflow calling this Owner RPC only after the read-only Cashier verification; PR #519 moves the attestation before verification without requiring another migration.

## Required release sequence

- Exact-head disposable migration replay, contract tests, PostgreSQL 17 backup/restore rehearsal, and 150-branch concurrency must pass.
- Align PR branch with Staging and rerun exact-head CI.
- Run the read-only hosted migration dry-run only with `confirm_hosted_migration_dry_run=true` and `confirm_hosted_migration_apply=false`.
- Review the dry-run output and migration dependencies before requesting separate `confirm_hosted_migration_apply=true`.
- After apply, verify source=remote=185, pending=0, remote-only=0.
- Request a separate `confirm_staging_mutations=true` before Owner Cashier attestation and authenticated E6.
- Production remains outside the workflow target and must not be changed.

## Preservation

DLC-HQ shared daily SKU capacity migration `20261222144721` remains canonical and already applied. Finance reseller lifecycle #474 and Delivery/POD #478 remain preserved. No migration ledger rows are edited to force parity.
