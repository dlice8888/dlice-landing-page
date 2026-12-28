# Master Staging migration inventory — 2026-12-28 (186 source / 180 applied)

## Why the inventory advanced

The Cashier access acceptance exposed a gap in the existing audited Owner RPC: when the designated Cashier membership and profile were already correctly restricted to POS, the RPC returned an idempotent no-op without writing a persistent Owner verification event. The read-only acceptance correctly rejected the missing audit evidence.

A forward-only migration, `20261228130000_audit_idempotent_cashier_access_verification.sql`, repairs that behavior. It preserves the existing permission transition and, on the already-correct no-op path, appends `tenant_membership_cashier_access_verified` with `verification_only=true`. The response includes `verified=true`. No existing migration was rewritten.

## Current source/remote reconciliation target

| Item | Count |
|---|---:|
| Canonical source migrations | 186 |
| Remote Staging applied (last read-only snapshot) | 180 |
| Expected pending source-only migrations | 6 |
| Remote-only history rows | 0 |

Exact pending set expected by the workflow:

1. `20261129170000_catalog_publication_active_product_guard.sql`
2. `20261223160000_reseller_payment_lifecycle_settlement_finance.sql`
3. `20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql`
4. `20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql`
5. `20261228120000_procurement_supplier_settlement_verified_evidence.sql`
6. `20261228130000_audit_idempotent_cashier_access_verification.sql`

The prior 184-source / 4-pending and 185-source / 5-pending baselines remain recognized for historical reconciliation only. The current candidate must reconcile exactly to the six-version set above before a hosted dry-run/apply is eligible.

## Required release sequence

- Exact-head disposable migration replay, contract tests, PostgreSQL 17 backup/restore rehearsal, and 150-branch concurrency must pass.
- Align PR #519 to the current Staging base and rerun CI on the final SHA.
- Run the read-only hosted migration dry-run only with `confirm_hosted_migration_dry_run=true` and `confirm_hosted_migration_apply=false`.
- Review the dry-run output and migration dependencies before requesting separate `confirm_hosted_migration_apply=true`.
- After apply, verify source=remote=186, pending=0, remote-only=0.
- Request a separate `confirm_staging_mutations=true` before the Owner Cashier attestation and authenticated E6.
- Production remains outside the workflow's target and must not be changed.

## Preservation

DLC-HQ shared daily SKU capacity migration `20261222144721` remains canonical and already applied. Finance reseller lifecycle #474 and Delivery/POD #478 remain preserved. No migration ledger rows are edited to force parity.
