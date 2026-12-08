# Historical POS cash-shift snapshot reconstruction — 2026-12-04

## Scope and evidence

Read-only inspection of Supabase staging project `higoadrzxnhzbbwhdbmh` identified seven paid cash sales in branch `QA-DLICE-A` (tenant `00000000-0000-4000-8000-000000000001`) without tender, receipt, or Finance journal evidence. Each sale is Rp100; all seven associated shifts are closed, with opening cash Rp0, expected cash Rp100, counted cash Rp100, and recorded variance Rp0. Each sale has one sale item, one KDS ticket and two stock movements.

The exact sale UUID allowlist is embedded in the migration. The migration adds a service-role-only RPC that refuses any shift not associated with one of those seven sales and rechecks tenant, branch, shift closure, operational evidence, payment finalization, Finance journal evidence, and cash variance before inserting one immutable cash-reconciliation snapshot, one shift-close snapshot, and an audit event.

## Safety and non-goals

- This is a new source migration only. It has **not** been applied to staging or production.
- No historical sale, tender, receipt, shift, stock, KDS, or Finance row is updated by this snapshot RPC.
- The RPC also reconstructs the immutable shift-close snapshot for the already-closed shift; it does not reopen or close shifts.
- The RPC is restricted to service-role execution, the fixed QA tenant/branch, and the exact reviewed sale IDs.
- Repeated calls return the existing matching snapshot; conflicting evidence fails closed.
- The RPC captures the linked Finance fiscal-period ID as provenance. It does not create, reopen, or assign fiscal periods. A null fiscal-period link remains an accounting acceptance blocker and must not be represented as full Finance E6.
- Staging execution remains behind the existing explicit workflow input `confirm_staging_mutations=true`. Production is audit-only.

## Acceptance sequence

1. Exact-head static/security checks and disposable PostgreSQL migration replay must pass.
2. Review SQL constraints, function ACL, immutable snapshot behavior, and the staging acceptance script.
3. Only after merge to staging, run the guarded staging workflow with explicit confirmation.
4. Verify exactly seven cash-reconciliation snapshots and seven shift-close snapshots, matching tenant/branch/shift/cashier identity, zero variance, one audit event each, and full tender/receipt/Finance/KDS/stock linkage.
5. Verify fiscal-period accounting treatment separately. Operational cash snapshot evidence alone is not a complete E6 closeout.
