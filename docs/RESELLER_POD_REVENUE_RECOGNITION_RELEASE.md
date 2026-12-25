# Reseller delivery POD and branch revenue recognition — Staging release note

## Migration
- `20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql`
- This migration follows the reseller payment lifecycle migration `20261223160000_reseller_payment_lifecycle_settlement_finance.sql`.
- Combined candidate inventory: **182 source migrations**. The read-only Staging reconciliation workflow checks 182 source files and 182 remote history rows only after both migrations have been approved and applied through the protected process.

## Scope
- Introduces seller-tenant-scoped reseller dispatch, dispatch-item, and proof-of-delivery evidence records.
- Binds delivered quantities to immutable reseller order-item snapshots using composite ownership constraints.
- Revenue recognition derives its amount from the order-item price snapshot and verified delivered quantity; callers cannot submit a revenue amount.
- Requires paid, approved/finalized reseller order, delivered dispatch, verified POD, active seller-branch assignment (or verified Platform Owner authority), open fiscal period, tenant-scoped advance/revenue mappings, and idempotency.
- Attributes Finance journal entries to the seller fulfillment branch.
- Legacy fulfillment recognition remains fail-closed.

## Release controls — NOT YET APPROVED
- This source migration is not applied to hosted Staging.
- Do not retarget to `staging`, merge, or apply until #473 and #474 are integrated in order and all candidate-SHA protected P01–P15, authenticated E6, migration replay, schema/negative tests, hosted history reconciliation, and backup/restore preflight have passed.
- Trusted delivery adapter wiring and its authenticated E2E evidence remain required; service-only evidence tables are not proof that the delivery provider is integrated.
- Required negative tests include cross-tenant/order-item FK mismatch, unverified/missing POD, non-delivered dispatch, wrong branch assignment, duplicate dispatch/idempotency, and cumulative over-fulfillment.
- Refund/reversal/return lifecycle remains a separate accounting acceptance requirement.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.
- Production must remain unchanged.

## Rollback
- No hosted apply or rollback is authorized by this note.
- If the migration is later applied, rollback planning must use a verified Staging backup/restore point and the migration-specific recovery plan; do not drop evidence or journal records to reverse financial activity.
