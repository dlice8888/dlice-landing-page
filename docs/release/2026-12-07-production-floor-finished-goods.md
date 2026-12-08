# D’Lice Production Floor: Raw Material and Finished Goods Separation

**Target:** staging only.  
**Primary migration:** `20261207124419_production_floor_finished_goods_separation.sql`  
**Staging migrations applied:** `20261207124419` and `20261207125258`.  
**Candidate forward-fix (not yet applied to shared staging):** `20261207131000_finished_goods_foreign_key_indexes.sql`.

## Operating model

`Raw Material → Production Batch → Finished Goods → POS`

- Raw-material stock is issued only when an authorized production batch is completed.
- Production completion records an immutable `production_output` event and creates a branch-scoped Finished Goods output balance.
- POS never reads or executes recipe/BOM to consume raw materials.
- The legacy global `products.stock_tracking_enabled` toggle is retired for POS stock control; tenant-scoped Finished Goods policy replaces it.
- POS reserves Finished Goods for pending payments, consumes the reservation on paid status, and releases unconsumed reservations on void/refund/partial-refund status.
- A paid refund does not automatically restock Finished Goods; returned product must pass inspection and a separately authorized restock workflow.
- Tenant/product Finished Goods tracking remains disabled by default. The QA E2E enables it only for the isolated QA fixture and disables it in cleanup.

## Confidential recipe/BOM controls

- Recipe list, authoring, costing, mapping, activation, approval, production prep/routing, and raw-material consumption RPCs require the Platform Owner identity at both Edge Function and database RPC boundaries.
- The staging-only tenant recipe-scope mapper is restored into the migration lineage and made Owner-only.
- Production batch list responses expose product/batch details only; they do not include ingredient lines or BOM quantities.
- Until a sealed production-kit/work-instruction workflow is implemented, the payload containing raw-material IDs and quantities for batch completion remains Platform Owner-only. Production staff may view and start batches but cannot submit the confidential consumption payload.
- Staging RLS deny policies currently prevent anon/authenticated reads of recipe and production tables. The candidate forward-fix additionally revokes direct Data API privileges on `recipes`, `recipe_ingredients`, `recipe_substitutions`, `production_batches`, and `production_consumptions`, so confidentiality does not depend on RLS alone.

## Finished Goods ledger and indexing

- `finished_goods_movements` is append-only. Staging verification confirms `service_role` can SELECT/INSERT but cannot UPDATE/DELETE; anon/authenticated have no direct access.
- The candidate forward-fix adds 13 covering indexes for foreign keys across `finished_goods_movements`, `finished_goods_reservations`, `production_batch_outputs`, and `tenant_finished_goods_policies`.
- The forward-fix is additive and idempotent; it does not rewrite existing stock, payment, receipt, Finance, or raw-material records.
- The candidate migration is committed to PR #239 but is not yet applied to the shared staging database.

## Finished Goods policy activation

The Platform Owner may enable tracking only after:
1. The tenant product catalog mapping is active and approved.
2. A completed production batch has a positive, unreserved Finished Goods output.
3. The Finished Goods output balance reconciles to the immutable production-output/sale ledger.
4. There are no unresolved pending POS sales for that tenant/product.

Disabling the policy is blocked while POS Finished Goods reservations remain open. Policy changes are audited with actor, tenant, product, prior/new state, and reason.

## Validation status

- Exact candidate head: `b176fd2a28ab4fd10b8883c0d685283372b770c2`.
- Free Quality Checks: **PASS**.
- Disposable local Supabase migration replay: **PASS**. All repository migrations replayed; all pgTAP tests passed, including 13 Finished Goods FK-index assertions and 5 confidential-table ACL assertions.
- Existing disposable POS/tenant probes: **PASS**, including the assertion that POS does not create raw-material movements or recipe snapshots.
- Vercel Preview: **READY** (Preview only).
- Staging schema preflight: primary Production Floor and ledger ACL migrations are applied. The new index/direct-grant forward-fix is not yet applied.
- Staging Edge Function `dlice-orders` is still version 103 and matches the current `staging` branch source; it does not yet contain the new Finished Goods actions from this PR. The PR branch contains the updated Edge Function and its two local dependencies are byte-identical to the deployed helpers.
- Staging positive E2E / protected Cashier POS E6: **NOT RUN**. PR #239 must first be accepted into the trusted `staging` branch, then the updated Edge Function and candidate forward-fix must be deployed/applied to staging, and the manual E6 workflow must be run with explicit mutation confirmation.
- Payment/tender/receipt/Finance reconciliation remains a separate required evidence chain; do not infer it from Finished Goods stock reconciliation.

## Data and release safety

- No production database, secret, environment, deployment, or release is modified.
- No historical paid sale, tender, receipt, Finance journal, or raw-material ledger is backfilled or rewritten.
- No production migration or deployment is authorized by this document.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`; do not weaken RLS, Auth, audit, or release gates.

## Rollback considerations

This migration set is forward-only in the application lineage. Do not drop or rewrite ledger rows to roll back. If a release blocker is found, disable the tenant/product Finished Goods policy after all pending reservations are resolved, preserve immutable ledger evidence, and ship a reviewed forward-fix migration. Never restore POS-side raw-material consumption as a rollback.
