# D’Lice Production Floor: Raw Material and Finished Goods Separation

**Target:** staging only.  
**Migration:** `20261207124419_production_floor_finished_goods_separation.sql`  
**Status:** migration `20261207124419` and ACL forward-fix `20261207125258` are applied to Supabase staging and recorded in migration history. The Finished Goods ledger ACL is verified: `service_role` has SELECT/INSERT only; UPDATE/DELETE are denied.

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
- Supabase staging only: both migrations were applied after disposable replay and explicit user authorization; preflight found zero production outputs, so no business data was seeded or rewritten.
- The service-role ACL forward-fix is applied and verified in staging. `service_role` cannot UPDATE or DELETE Finished Goods ledger rows.
- No production database, secret, environment, deployment, or release is modified. Do not apply any of these migrations to production.

## Validation status

- Exact-head disposable migration replay, pgTAP, repository contracts, KDS/offline, procurement, tenant-boundary and CORS workflows: **PASS** on implementation head `eefc89d9018bcd6d324af20ae605c90f5c6388cf` (9/9 workflows).
- Vercel Preview: **READY** on the implementation head; Preview only.
- Staging read-only schema/ACL preflight: **PASS**; production batch/output/Finished Goods ledger/reservation/policy rows are currently zero.
- Staging positive E2E is **NOT RUN**. The protected Cashier POS E6 workflow must run on the trusted `staging` branch after this implementation is accepted there. It must prove production batch → raw-material issue → Finished Goods output → POS sale → KDS/fulfillment → cash close and Finished Goods ledger reconciliation.
- Payment/tender/receipt/Finance reconciliation remains a separate required evidence chain; do not infer it from Finished Goods stock reconciliation.

## Rollback considerations

This migration is forward-only in the application lineage. Do not drop or rewrite ledger rows to roll back. If a release blocker is found, disable the tenant/product Finished Goods policy after all pending reservations are resolved, preserve immutable ledger evidence, and ship a reviewed forward-fix migration. Never restore POS-side raw-material consumption as a rollback.
