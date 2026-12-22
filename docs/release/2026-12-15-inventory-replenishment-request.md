# Inventory v2 — Replenishment Request

The Inventory v2 replenishment suggestion view is advisory. This change adds an auditable request record generated from the current server-side suggestion; it deliberately does not auto-create a purchase requisition, purchase order, or stock ledger movement.

## Behavior

- The caller supplies only the policy ID, idempotency key and optional note.
- The database re-reads the live suggestion and derives the suggested base quantity, available quantity, min/max/reorder policy snapshot, lead time and inventory base unit.
- The database validates tenant membership, inventory permission and branch access.
- One open request per policy is allowed. Idempotency keys are tenant-scoped and payload-fingerprinted.
- Request creation writes an append-only event.
- Edge actions: `create-replenishment-request` and `list-replenishment-requests`.

## Procurement boundary

A request is not a purchase requisition or PO. Procurement must review supplier, pricing, tax, delivery and approval policy before converting a request into a procurement document. No client-supplied estimated price is accepted here, avoiding approval-threshold manipulation. No inventory quantity is changed.

## Acceptance

- Exact-head disposable migration replay and quality contract tests.
- Authenticated tests for valid branch, wrong tenant/branch, missing inventory permission, stale/no-longer-required suggestion, duplicate idempotency with altered payload, and duplicate open request.
- Reconcile request snapshots to the underlying replenishment policy and stock ledger balances.
- P01–P09 and authenticated E2E before E6.
