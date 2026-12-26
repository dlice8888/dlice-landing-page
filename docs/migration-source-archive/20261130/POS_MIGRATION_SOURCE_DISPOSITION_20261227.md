# POS migration source disposition — 2026-12-27

## Active POS migration sources retained in Domain 02 PR #452

- `20261129180000_pos_atomic_receipt_persistence.sql`: active receipt persistence migration. The archive copy is provenance only.
- `20261130121101_pos_hq_manual_payment_cross_tenant.sql`: active HQ manual-payment and Midtrans legacy-creation retirement migration. It drops new payment-intent/Snap-attachment RPCs; the verified historical webhook path remains service-role-only.
- `20261130121103_pos_cash_tender_single_atomic_finalize.sql`: active atomic tender/finalization migration. The later forward-fix migration restores one idempotent preallocated cash tender and the finalizer reuses it.

## Archived/superseded POS candidates

- `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql`: retired alias; canonical applied migration `20261129171431` remains active.
- `20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql`: corrected same-version draft. The active `20261129133000_pos_single_cash_tender_allocation.sql` is restored byte-for-byte from the Staging source baseline. Never rewrite an applied migration under its existing version.

## Domain 18 ownership

`20261130121102_harden_owner_branch_assignment_json_boolean.sql` and its archive provenance are moved to Domain 18 Security PR #306. It is not part of the POS PR's active migration inventory. The migration remains preserved and is guarded by the Owner branch-assignment security contract in #306.

No hosted migration has been applied. All active source-only migrations remain pending until migration provenance, replay, backup/restore and explicit Staging approval are complete.
