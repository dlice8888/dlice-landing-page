# Inventory bin-level ledger foundation — 15 December 2026

## Scope

Migration `20261215150000_inventory_warehouse_bin_stock_bucket_replenishment.sql` adds a tenant/branch/warehouse-scoped bin catalog, an append-only stock ledger, derived balance and replenishment-suggestion views, replenishment policies, and a service-role-only posting RPC.

### Data model

- `warehouse_bins`: addressable storage locations under one branch warehouse.
- `inventory_stock_ledger`: immutable signed quantity deltas, normalized to `inventory_items.unit`, tagged by stock bucket, source UOM, approved conversion, reference and idempotency fingerprint.
- Stock buckets: `available`, `reserved`, `quarantine`, `damaged`, `in_transit`.
- `inventory_stock_balances`: derived from ledger rows; no mutable balance cache is introduced.
- `inventory_replenishment_policies` and `inventory_replenishment_suggestions`: min/max/reorder/lead-time configuration and advisory suggestions only.

## Security and invariants

- New tables use forced RLS, deny-all direct anon/authenticated policies and service-role-only policies/grants.
- Posting RPC is SECURITY DEFINER with empty search_path and service_role EXECUTE only.
- Posting validates active tenant item mapping, branch membership/scope, warehouse/bin ownership, approved effective UOM conversion, idempotency payload consistency, and prevents a stock bucket from becoming negative.
- Ledger records are append-only by design; stock levels are computed from signed events.
- The UOM factor is interpreted as the number of base units represented by one source unit.

## Explicit non-scope / rollout blockers

- No historical stock movement, branch_inventory or opening balance is copied into the new ledger. A controlled opening-balance migration/reconciliation must be designed and approved separately.
- Existing `stock_counts` remains the legacy branch-level workflow. It is not yet upgraded to bin/bucket-aware stocktake posting and must not be represented as complete.
- Replenishment suggestions do not create purchase orders; procurement approval and idempotent PO creation remain a separate workflow.
- This migration is source-only in PR #298 until exact-head disposable replay and review pass. It has not been applied to Staging or Production.
- Authenticated browser/Edge E2E, P01–P09, operational ledger reconciliation and E6 acceptance remain required.

## Validation

The migration and pgTAP contract run on PR #298 exact HEAD. Static checks require this rollout note. No fixture data is created by the test.
