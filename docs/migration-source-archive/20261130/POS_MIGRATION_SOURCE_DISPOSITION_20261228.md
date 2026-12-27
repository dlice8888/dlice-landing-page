# POS migration source disposition — 2026-12-28

## Canonical Staging inventory

This is the current disposition for the historical POS migration candidates. Files under this directory are **provenance evidence only**. They are not executable migration sources. The only executable migration sources are files under `supabase/migrations/`.

Read-only reconciliation on Staging SHA `9769ff9a104c3f09ebda3569b4ac3f65a402c832` found 184 unique source migration versions, 180 remote applied versions, zero remote-only versions, and exactly four source-only versions:

- `20261129170000` — active-product catalog publication guard (Domain 05; source-only).
- `20261223160000` — reseller payment lifecycle, settlement and Finance (#474; source-only).
- `20261224120000` — reseller delivery POD and branch revenue recognition (#478; source-only).
- `20261227162100` — Owner branch-assignment required-start-date hardening (source-only).

The DLC-HQ shared daily SKU capacity migration `20261222144721` is an active source migration and is present in remote applied history. Its disposable concurrency test passed at 100/100 shared capacity.

## Historical POS source disposition

- `20261129133000_pos_single_cash_tender_allocation.sql` is the applied Staging source. Never rewrite an applied migration under the same version. The corrected candidate copy is retained here for provenance only.
- `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql` is a retired alias and is not active.
- `20261129180000_pos_atomic_receipt_persistence.sql`, `20261130121101_pos_hq_manual_payment_cross_tenant.sql`, and `20261130121103_pos_cash_tender_single_atomic_finalize.sql` are historical, unapproved candidates. They are absent from the current active source inventory and remote migration history. They must not be moved back into `supabase/migrations/` or applied without a new dependency review and explicit Staging approval.
- `20261130121102_harden_owner_branch_assignment_json_boolean.sql` is a historical candidate. The current forward hardening is `20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql`; the latter is the canonical source-only migration.
- The current POS payment policy allows manual bank transfer/QRIS only for reseller accounts. Historical drafts that permit HQ payment instructions for Standard accounts do not represent the current policy and must not be treated as acceptance evidence.

## Runtime and deployment boundary

The source Edge Function `pos-midtrans-payment` is retired and returns HTTP 410. The separate verified Midtrans webhook remains distinct. Read-only inspection found the legacy payment-intent RPCs still exist in hosted Staging; they are not newly exposed by the retired Edge endpoint. The old `20261130121101` candidate drops those RPCs and is therefore blocked until historical provider-event disposition, function versions and webhook replay are independently reviewed.

The old split-tender pgTAP candidate is not part of the active suite: it expects an executable split-tender RPC, while current POS checkout explicitly fails closed for split tender until provider verification is certified.

No hosted migration apply, migration-history repair, Auth mutation, business transaction, release-gate opening, or Production change is authorized by this archive. Hosted migration apply remains a separate explicit confirmation and defaults false.

## Exact evidence

- Current Staging migration source count: 184.
- Remote applied history count: 180.
- Pending source-only versions: exactly the four listed above.
- Remote-only versions: 0.
- Disposable full migration replay: PASS.
- DLC-HQ shared capacity concurrency: PASS, reconciled 100/100.
- Backup/restore preflight and 150-branch concurrency preflight: PASS on the latest PR exact-head acceptance run.
- Protected P01-P15, remote migration workflow reconciliation and authenticated E6: not yet executed on trusted Staging manual dispatch; remain BLOCKED, not PASS.
- Production remains unchanged.
