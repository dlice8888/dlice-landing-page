# Kitchen → Finished Goods → Inventory v2 Bridge

## Purpose

Finished Goods remains the operational source ledger for batch outputs and POS sale consumption. This bridge mirrors those immutable source movements into the bin/bucket Inventory v2 ledger only after an explicit product-to-inventory mapping has been requested and independently approved.

## Mapping lifecycle

1. An authenticated inventory-authorized branch user requests a mapping: tenant product → tenant inventory item → warehouse → bin → base unit.
2. The database validates active tenant product/item catalog mappings, active warehouse/bin scope and exact equality between mapping base unit and inventory item base unit. No implicit UOM conversion is assumed.
3. A different authorized user approves or rejects the request (SoD). The approval revalidates the catalog and location scope.
4. Each Finished Goods `production_output` or `sale` event is enqueued once in `finished_goods_inventory_outbox`.
5. An authorized branch user processes the source movement. Production output posts positive Available stock; POS sale posts a negative Available issue. Both use `inventory_post_stock_ledger` with a deterministic source-movement idempotency key.

## Fail-closed behavior

- Missing mapping marks the outbox event `blocked / MAPPING_REQUIRED`; no inventory quantity is fabricated.
- Unsupported source movement types are blocked.
- Insufficient Available stock or ledger RPC errors abort the processing transaction; the event remains retryable and no false posted status is recorded.
- Direct client DML is denied. Service role has read-only table grants; writes use controlled SECURITY DEFINER RPCs and the source trigger.
- No opening balances are migrated or inferred.
- This bridge does not replace the existing Finished Goods ledger; it provides an auditable mirror into Inventory v2.

## Required acceptance

- Exact-head disposable canonical migration replay and pgTAP/quality contracts.
- Authenticated positive/negative tests for mapping request, independent approval, wrong tenant/branch, inactive catalog/location, unit mismatch, missing mapping, retry/idempotency, insufficient stock and sale/output mirroring.
- Reconcile every source Finished Goods movement against exactly one outbox event and every posted outbox event against exactly one Inventory v2 ledger row.
- P01–P09, authenticated browser E2E and database reconciliation before E6.

No Staging or Production migration is applied by this PR.
