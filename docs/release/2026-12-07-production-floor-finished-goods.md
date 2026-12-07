# D’Lice Production Floor: Raw Material and Finished Goods Separation

**Target:** staging only.  
**Migration:** `20261207124419_production_floor_finished_goods_separation.sql`  
**Status:** applied to Supabase staging as migration `20261207124419`; service-role ledger ACL forward-fix `20261207125258` is applied and verified in staging.

## Operating model

`Raw Material → Production Batch → Finished Goods → POS`

- Raw-material stock is issued only when an authorized production batch is completed.
- Production completion records an immutable `production_output` event and creates a branch-scoped Finished Goods output balance.
- POS never reads or executes recipe/BOM to consume raw materials.
- The legacy global `products.stock_tracking_enabled` toggle is retired for POS stock control; tenant-scoped Finished Goods policy replaces it.
- POS reserves Finished Goods for pending payments, consumes the reservation on paid status, and releases unconsumed reservations on void/refund/partial-refund status.
- A paid refund does not automatically restock Finished Goods; returned product must pass inspection and a separately authorized restock workflow.

## Confidential recipe/BOM controls

- Recipe list, authoring, costing, mapping, activation, approval, production prep/routing, and raw-material consumption RPCs require the Platform Owner identity at both Edge Function and database RPC boundaries.
- The staging-only tenant recipe-scope mapper is restored into the migration lineage and made Owner-only.
- Recipe tables remain inaccessible directly to authenticated clients.
- Production batch list responses expose product/batch details only; they do not include ingredient lines or BOM quantities.
- Until a sealed production-kit/work-instruction workflow is implemented, the payload containing raw-material IDs and quantities for batch completion remains Platform Owner-only. Production staff may view and start batches but cannot submit the confidential consumption payload.

## Finished Goods policy activation

Tenant/product Finished Goods tracking is disabled by default. The Platform Owner may enable it only after:
1. The tenant product catalog mapping is active and approved.
2. A completed production batch has a positive, unreserved Finished Goods output.
3. The Finished Goods output balance reconciles to the immutable production-output/sale ledger.
4. There are no unresolved pending POS sales for that tenant/product.

Disabling the policy is blocked while POS Finished Goods reservations remain open. Policy changes are audited with actor, tenant, product, prior/new state, and reason.

## Data and release safety

- No historical paid sale, tender, receipt, Finance journal, or raw-material ledger is backfilled or rewritten.
- Existing production outputs receive an opening `production_output` ledger event so their current balances can be reconciled.
- The old order payment/fulfillment trigger is removed; the POS BOM helper becomes inert; the legacy POS ingredient-consumption block is removed from `erp_create_pos_sale_idempotent`.
- Supabase staging only: migration `20261207124419` applied after disposable replay and explicit user authorization; no business data was seeded or rewritten (preflight found zero production outputs).
- Forward-fix `20261207125258_finished_goods_ledger_service_role_acl.sql` is pending exact-head CI and staging application.
- No production database, secret, environment, deployment, or release is modified. Do not apply any of these migrations to production.

## Validation still required

- Exact-head disposable migration replay and pgTAP after the service-role ACL forward-fix.
- Node contract tests for Owner-only recipe access, production floor separation, reservation lifecycle, and immutable Finished Goods ledger.
- Staging E2E: production batch issues raw materials → finished goods output → POS sale consumes finished goods only → KDS/fulfillment and ledger reconciliation.
- Protected Cashier POS E6 acceptance workflow on exact staging SHA.
- Reconcile payment/tender/receipt/Finance separately from Finished Goods stock movements.

## Rollback considerations

This migration is forward-only in the application lineage. Do not drop or rewrite ledger rows to roll back. If a release blocker is found, disable the tenant/product Finished Goods policy after all pending reservations are resolved, preserve immutable ledger evidence, and ship a reviewed forward-fix migration. Never restore POS-side raw-material consumption as a rollback.
