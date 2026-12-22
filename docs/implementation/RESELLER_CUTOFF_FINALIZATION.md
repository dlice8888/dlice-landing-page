# Reseller cutoff price finalization

## Scope

This candidate implements the reseller order pricing lifecycle for the D'Lice Cookies vertical. It is a forward-only Staging candidate; it has not been applied to the shared Staging database or Production.

## Business rule

- A reseller submits a provisional order before the H-2 cutoff.
- The cutoff instant is 00:00 on fulfillment date minus two calendar days in the reseller branch's persisted IANA timezone (Asia/Jakarta for the D'Lice central reseller workflow).
- Before cutoff, the reseller may replace the provisional product quantities using an optimistic state version and an idempotency key.
- At or after cutoff, the server locks the order and resolves each product line independently using the highest minimum-quantity reseller tier reached.
- The selected policy must be Owner-authored, active at the persisted cutoff instant, central-scope, and from the order's seller tenant.
- Reseller tier 1 must equal the standard buyer retail price at that same cutoff instant.
- The finalizer writes immutable order items and price-policy snapshots, total, finalization timestamp/key, and an audit event in one database transaction.
- Repeated create, edit, and finalization requests replay their stored result; mismatched idempotency payloads are rejected.
- Payment status cannot change until pricing is finalized. The reseller UI withholds final price and amount while the order remains provisional.

## HQ order approval

- Provisional create inserts exactly one pending `order` approval in `reseller_order_approvals`.
- The Owner approval inbox lists orders only after their price has been finalized.
- Only an active Platform Owner may approve/reject, with a required reason.
- Approval decisions are idempotent for the same actor/decision/reason and immutable after the decision is recorded.
- Payment status remains blocked until price is finalized and HQ order approval is approved.
- Tenant Owner/Admin retain tenant-wide branch scope; branch-scoped operational roles require an active branch assignment. No operational branch member is currently assigned in the hosted reseller tenant.

## Database and Edge contract

Migration: `20261222183000_reseller_cutoff_provisional_finalization.sql`.

RPCs:
- `dlice_create_reseller_sales_order_provisional`
- `dlice_edit_reseller_sales_order_provisional`
- `dlice_finalize_reseller_sales_order`
- `dlice_finalize_due_reseller_sales_orders`
- `dlice_list_reseller_sales_orders` (updated to distinguish provisional and finalized lines)

All lifecycle and approval RPCs are service-role-only. The Edge Function remains the authenticated user boundary and passes the actor identity and branch context to the database. Provisional line data, edit-idempotency evidence, and approval records have forced RLS and no direct anon/authenticated grants.

## Operational finalization trigger

A dedicated `pg_cron` job invokes the private `internal.run_reseller_cutoff_finalizer(100)` wrapper every minute. It runs as the PostgreSQL `postgres` database session, not as an end-user JWT. The Edge Function does not invoke the global batch finalizer from reseller list/create requests, preventing a branch actor from triggering a cross-tenant batch operation. Each run is recorded in `internal.reseller_cutoff_finalizer_runs` with counts, status, and error summary; records are retained for 30 days. Alert delivery still needs to be connected before unattended operations are accepted.

## Verification gates

- Disposable local Supabase migration replay and the pgTAP suite must pass on the exact PR head.
- Authenticated application E2E must cover create before cutoff, edit/replay, exact cutoff boundary, effective policy selection, tier-1 parity, multiple SKUs, tenant/branch denial, concurrent finalization, immutable snapshots, and payment-before-finalization denial.
- Reconcile order header totals to order items, policy snapshots, payment instructions, payment records, settlement and Finance postings.
- Do not enable buyer/POS release flags or change Production as part of this reseller lifecycle PR.

## Current status

Draft PR #442. The current Staging baseline has 177 source migrations and 177 applied versions; this candidate adds one new source migration that is not applied to Staging. The PR's disposable replay and pgTAP evidence are pending. No shared Staging or Production business data has been changed.


## Scheduler and edit-idempotency refinement — 22 Dec 2026

- The `pg_cron` scheduler now runs every minute without depending on a reseller user request.
- A private `internal.reseller_cutoff_finalizer_runs` ledger records success, partial failure, failure, counts, timestamps and sanitized error state; API roles have no schema/table/function access.
- The finalizer accepts the trusted `postgres` scheduler session or a `service_role` JWT; it still rejects `anon` and `authenticated`.
- Provisional edit idempotency key is now passed from the reseller UI through the Edge Function to the RPC; the UI retains the key for retries.
- The latest exact-head migration replay and pgTAP results are pending for this refinement.
