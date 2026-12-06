# POS fulfillment lifecycle and E6 acceptance — 2026-12-06

## Scope

Migration `20261206200000_pos_sale_fulfillment_transition_atomic.sql` introduces an atomic, service-role-only POS fulfillment transition RPC. The authenticated Edge action is `erp-transition-pos-fulfillment`; it requires the caller's POS or Orders permission and verifies the requested branch before deriving tenant scope from the database.

The RPC enforces:
- active tenant/branch membership through `pos_actor_can_access_branch`;
- optimistic concurrency using the aggregate `version`;
- actor/tenant-scoped idempotency with a SHA-256 payload fingerprint;
- separate `order_status` and `fulfillment_status` updates;
- append-only order and fulfillment transition events;
- one audit record for each transition.

## Transition contract

| Fulfillment transition | Required current state | Resulting order status |
|---|---|---|
| `queued → accepted` | queued | confirmed |
| `accepted → preparing` | accepted | preparing |
| `preparing → ready` | preparing | ready_for_pickup, or waiting_for_courier for delivery |
| `ready → dispatched` | ready, delivery only | in_delivery |
| `ready → fulfilled` | ready, non-delivery | completed |
| `dispatched → fulfilled` | dispatched, delivery only | completed |
| `accepted/preparing/ready/dispatched → failed` | nonterminal | delivery_issue |
| `queued/accepted/preparing/ready → cancelled` | not dispatched | cancelled |

A transition with a stale version is rejected. Replaying the same idempotency key and payload returns the original result; reusing that key with a different payload is rejected.

## Staging E6 test path

The existing protected `Staging Cashier POS E6 Acceptance` workflow runs the QA-only path on the fixed `QA-DLICE-A` branch. The updated `tests/staging/kds-pos-stock-positive.mjs` now verifies:
1. authenticated Cashier POS sale and exact cash tender allocation;
2. offline replay idempotency;
3. POS fulfillment aggregate and order/fulfillment status transitions through `fulfilled`;
4. two event rows (order + fulfillment) and one audit record per transition;
5. KDS queued → accepted → preparing → ready → served;
6. effective recipe and exact stock movement;
7. immutable receipt, posted Finance journal and POS reconciliation;
8. cash-drawer reconciliation, immutable shift-close snapshot and audit.

The workflow is manual-dispatch only and requires `confirm_staging_mutations=true`, the trusted `staging` ref, and the staging Environment credentials. This PR does not trigger it or mutate staging.

## Release status

- Repository implementation: pending exact-head CI and review.
- Disposable migration replay: pending CI.
- Staging E6: not yet executed; must produce the sanitized PASS artifact before any DONE/E6 claim.
- Production: no change.
