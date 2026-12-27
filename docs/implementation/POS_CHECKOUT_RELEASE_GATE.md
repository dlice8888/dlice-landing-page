# Domain 02 — POS & Checkout release boundary

Date: 2026-12-27. This document records the source reconciliation of omnibus PRs #481/#482.

## Active Staging behavior retained

- Standard buyer POS checkout remains cash-only until provider verification is certified.
- Manual bank transfer/static QRIS is Reseller-only in the current policy resolver; the account type is resolved server-side and is never trusted from browser input.
- The Edge router does not expose manual-payment submission/list/decision actions. The candidate HQ workflow is not enabled.
- New Midtrans payment-intent creation is not part of the active cashier checkout path. Historical provider-event reconciliation remains separate.
- Refund creation now validates the canonical Executive approval ID and positive approval version returned by the atomic refund RPC, in addition to tenant/branch scope, requested status and remaining balance.

## Candidate migration disposition

The following #482 candidate migrations are preserved byte-for-byte under `docs/migration-source-archive/20261130/` and are not active migrations:

- `20261129180000_pos_atomic_receipt_persistence.sql`
- `20261130121101_pos_hq_manual_payment_cross_tenant.sql`
- `20261130121103_pos_cash_tender_single_atomic_finalize.sql`
- `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql` (duplicate timestamp alias)
- `20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql`

The associated Standard+Reseller HQ manual-payment pgTAP/runtime fixtures and legacy payment-policy tests are archived under the same folder. They are not executed by the active disposable replay because they validate an unapproved expansion beyond the current Reseller-only policy. The Owner branch-assignment candidate is separately reconciled by Domain 15 PR #502.

## Current source inventory

This clean Domain 02 PR adds no active migration version. It retains the Staging source baseline at 182 versions, with the two known source-only pending versions #474 (`20261223160000`) and #478 (`20261224120000`). No hosted migration or business fixture was applied.

## Safety

No live payment, manual proof, tender, receipt, refund, Auth identity, branch assignment, hosted DDL, or Production mutation was performed. Both tenant/public release flags remain false.
