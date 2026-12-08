# Public checkout — Owner-managed Standard price policy

**Date:** 2026-12-06  
**Scope:** Feature-branch implementation for public Standard retail checkout. This document does not authorize staging or production rollout.

## Authoritative price source

Public Standard checkout must resolve each product line through `public.dlice_resolve_customer_product_price` using the Standard customer type, the seller tenant derived from the selected locked branch, the product, requested quantity, and one database timestamp for the checkout statement.

The browser does not submit an authoritative price, policy ID, seller tenant ID, or price version. The database derives tenant and branch scope from the branch row and rejects the order if an active approved policy does not uniquely resolve. There is deliberately no fallback to `products.unit_price_idr`.

## Atomicity and order-item evidence

The replacement `public.create_order_with_reservations` function resolves all cart lines before inserting the order. The resolved values are cached in the function's transaction-local JSON value and then used for order items and reservations. Any missing policy, invalid price range, capacity error, or insert failure aborts the transaction, so the order and reservations do not partially persist.

Each new `order_items` row stores:
- policy ID and version;
- customer type and resolution scope;
- policy effective timestamp and database resolution timestamp;
- resolved unit price in the existing `unit_price_idr` column;
- a structured `price_snapshot` containing tenant, branch, product, quantity, unit/line total, policy identity and timestamps.

Once a snapshot exists, the database trigger rejects changes to the unit price or any policy/snapshot field. Historical rows without a snapshot remain unchanged; no historical price is inferred or backfilled by this migration.

## Validation and limitations

The accompanying pgTAP test checks the new columns, immutable trigger, authoritative resolver wiring, branch-derived seller tenant, and removal of the legacy base-price fallback. This is a schema/function-contract test, not an authenticated browser E2E test.

Required before release:
1. Exact-head disposable migration replay and pgTAP execution.
2. Owner-authenticated setup of Standard retail policies for every active public product and relevant branch scope.
3. Positive checkout tests for central/regional/branch precedence and effective-date boundaries.
4. Negative tests for missing policy, inactive/unapproved catalog mapping, quantity mismatch, forged browser price, and out-of-range values.
5. Authenticated public checkout E2E with order-item snapshot and reservation verification.
6. Payment, receipt, stock, production/fulfillment and Finance reconciliation to E6 evidence.

## Release boundary

No staging migration or Edge deployment is included. Do not enable public tenant routing or tenant isolation release flags through this change. Staging migration history provenance must be reconciled before any staging migration batch, and production remains audit-only.
