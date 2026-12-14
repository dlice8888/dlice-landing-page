# Procurement Requisition Tenant Scope — 2026-12-15

## Scope

This change hardens the existing Purchase Requisition lifecycle so Inventory replenishment can be handed to Procurement without treating a branch ID or service-role RPC as sufficient authorization.

## Database changes

- Adds and backfills `tenant_id` on requisition headers and lines from the owning branch/requisition.
- Fails the migration if any existing requisition or line cannot resolve its tenant; no tenant is guessed.
- Adds composite tenant/branch and tenant/requisition foreign keys.
- Enables and forces RLS on both requisition tables.
- Removes direct table DML from `service_role`; the Edge Function retains read access while writes run through controlled RPCs.
- Adds a database-side actor assertion for active tenant membership, branch authorization, Procurement permission and Owner-only approval/conversion.
- Enforces requester/approver SoD in the database, not only in the Edge Function.
- Revalidates tenant inventory catalog mapping at requisition creation and PO conversion.
- Copies `category_snapshot` and `line_total_idr` when converting requisition lines into PO lines.

## Compatibility

The existing RPC signatures are retained, so the current `dlice-orders` Edge Function does not need to send a caller-supplied tenant ID. The database derives tenant scope from the selected branch and validates the actor against it.

The migration does not create opening balances, infer supplier prices, or automatically convert replenishment suggestions into purchase requisitions. Requisition estimates remain explicit input; Procurement/Owner review is still required.

## Validation

- Static contract added to Free quality checks.
- pgTAP contract covers tenant columns/FKs, forced RLS, direct DML denial, server-only RPCs, empty search path, branch/tenant authorization, approval SoD and PO conversion mapping.
- Disposable migration replay must pass on the exact PR head before merge.
- No Staging or Production migration is applied by this PR.
