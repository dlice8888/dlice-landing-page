# Inventory UOM Conversion Approval Lifecycle

Date: 2026-12-15

## Scope
This change adds a controlled request/review workflow for tenant-scoped inventory unit conversions.

## State and authorization
- Requests begin in `pending` and can be approved or rejected once.
- The requester must have active inventory permission and branch access through the authenticated Inventory Operations Edge Function.
- The reviewer must be a different user from the requester and independently pass the same tenant/branch inventory authorization.
- The database RPC rechecks branch authorization and separation of duties; caller-supplied actor IDs are derived from the verified Auth user by the Edge Function.
- Approved requests create an effective-dated row in `inventory_uom_conversions`, which is the only conversion source consumed by Inventory v2 count and ledger procedures.
- Overlapping effective windows for the same tenant/item/from-unit/to-unit pair are rejected under a transaction advisory lock.

## Audit and privilege boundary
- Request and review events are append-only.
- Request/review RPC execution is service-role-only and the Edge Function is the authenticated orchestration boundary.
- Direct DML on the approved conversion table is revoked from service_role so a caller cannot bypass the approval RPC.
- Client roles cannot read or mutate request tables directly.

## Operational acceptance still required
- Disposable migration replay and exact-head quality checks.
- Authenticated staging requester → independent reviewer positive path.
- Negative tests: unauthenticated, wrong tenant, wrong branch, missing inventory permission, self-approval, duplicate idempotency key with altered payload, overlapping effective dates, and review replay.
- Verify conversion factor in stocktake base-quantity calculation and resulting ledger variance.
- P01–P09 and database reconciliation remain required before E6.
