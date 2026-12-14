# Order Management — implementation contract and readiness

Date: 2026-12-14
Target line: `staging`
Preparation branch: `prep/order-management-gap-contracts-20261214`
Status: `PREPARATION ONLY — NOT IMPLEMENTED / NOT ACCEPTED`

## Scope from the canonical Order Management baseline

| Feature ID | Gap | Required behavior |
|---|---|---|
| D03-F01 | Order Queue | Unified online + POS queue; tenant and branch scope enforced server-side; stable cursor pagination; filters do not leak cross-branch records. |
| D03-F03 | Cutoff & Branch Capacity | Resolve branch-local business date/timezone, operating hours, cutoff, exception calendar and slot capacity; reject closed/full slots atomically. |
| D03-F04 | Branch Failover | Select only active, eligible branches covering the delivery/service area; rank deterministically; reserve capacity atomically; record primary and fallback decisions; never silently move an accepted order. |
| D03-F05 | Transaction Concurrency | Idempotency key plus unique constraints/row locks; one order/one reservation/one payment intent per logical checkout; safe retry and stale-version rejection. |
| D03-F06 | Order Timeline | Append-only event history across payment, operational, fulfillment and reservation states; expected-version checks; source-event and request idempotency. |
| D03-F09 | Cancellation & Refund | Authorized request/decision workflow, separation of duties, release reservations, provider-confirmed refund, tender reversal, receipt/stock/Finance compensation; never mark refunded from caller input alone. |
| D03-F10 | Order Notifications | Consent-aware outbox, transactional enqueue, worker lease/claim, retry/backoff/dead-letter, provider idempotency, delivery attempts and audit trail. |

## Non-negotiable invariants

1. Tenant and branch scope must be derived/validated on the server. Client-supplied tenant, branch, price, status, or provider references are not authorization.
2. All write paths are atomic at the database boundary or use a durable idempotent outbox/saga with explicit compensation.
3. Capacity reservation and checkout concurrency must serialize on the same branch/date/slot key. A preflight count followed by an unlocked insert is not acceptable.
4. Branch failover must preserve customer-selected constraints and service-area eligibility; once accepted, reassignment requires an auditable transition and customer-visible timeline event.
5. Status dimensions remain separate: payment, operational, fulfillment and reservation. Do not collapse them into one status.
6. Customer tracking/cancellation uses a high-entropy token stored only as a hash, rate-limited server-side; no raw token in logs.
7. Refund completion requires verified provider settlement/reversal and matching Finance evidence. Failed compensation remains visible and retryable; it is not silently marked complete.
8. Notification delivery requires recorded consent for the channel. Suppressed messages are retained as evidence; no send occurs without consent.
9. Keep `TENANT_ISOLATION_RELEASED=false`, `PUBLIC_TENANT_ROUTING_RELEASED=false`, and `BRANCH_OPS_WORKFLOWS_RELEASED=false` until their independent gates pass.
10. No production mutation. No staging migration apply, schema_migrations edit, merge, or release-gate change in this preparation phase.

## Required implementation slices

### A. Order Queue
- Query online orders and POS sales through a server-side adapter/RPC with explicit actor identity and allowed branch set.
- Stable keyset cursor: `(created_at, id)`; cursor must not be only a timestamp.
- Validate channel/status filter allowlists and cap page size.
- Tests: own-branch visibility, denied branch, foreign tenant, empty scope, cursor ties, invalid filter, limit bounds.

### B. Cutoff, capacity and branch failover
- One canonical resolver for tenant business timezone, branch hours, date exceptions, cutoff and slot capacity.
- Use a transaction-scoped lock on `tenant_id + branch_id + service_date + slot`; reserve with a conditional update where `reserved_count < capacity`.
- Failover candidates must be active, service-area eligible, operationally enabled and able to reserve the requested slot. Deterministic ordering by configured priority then stable branch ID.
- Record each candidate and rejection reason; record final branch and reservation atomically.
- Tests: exact cutoff boundary, timezone/DST, overnight/closed exception, last-slot race, capacity zero/full, concurrent same-slot checkout, primary-full fallback, all-candidates-full, out-of-area branch, inactive branch.

### C. Transaction concurrency and order identity
- Use client-generated idempotency key scoped to tenant + channel + actor/customer; persist request fingerprint to detect key reuse with different payload.
- Generate business order number in the same transaction as order creation; enforce uniqueness in database.
- Use `SELECT ... FOR UPDATE` / optimistic `version` for state transitions and return a stable duplicate result on retry.
- Tests: simultaneous identical requests, same key/different payload, different keys/same cart, serialization retry, unique number generation under load, stale version.

### D. Timeline
- Append-only event table and canonical event writer; no direct client writes.
- Each transition records old/new status, actor/source, event ID, idempotency key, expected version and timestamp.
- Customer timeline is token-scoped and redacts internal notes/PII.
- Tests: duplicate event, source-event collision, stale version, immutable history, customer token scope, cross-tenant denial.

### E. Cancellation and refund
- Keep customer request separate from staff approval and Finance/provider processing.
- Require branch authorization and separation-of-duties for staff decisions; require Finance role for refund authorization.
- Release active reservations only when cancellation transition commits.
- Provider webhook/processor idempotency keyed by provider event and refund request; update order/refund/receipt/stock/Finance atomically or via explicit recoverable saga.
- Tests: unpaid cancel, paid cancel request, denied approver, same actor SoD, duplicate request, provider duplicate webhook, failed provider refund, tender reversal failure, Finance posting failure, stock return eligibility, terminal/fulfilled order rejection.

### F. Notifications
- Insert outbox event in the same transaction as the business status transition.
- Claim with `FOR UPDATE SKIP LOCKED` and bounded lease; expired lease is reclaimable.
- Retry with bounded exponential backoff and dead-letter after configured attempts; persist every attempt.
- Verify consent at enqueue and again immediately before send; never log recipient/token/message secrets.
- Tests: no consent, revoked consent, duplicate event, worker crash/lease expiry, transient retry, permanent failure, provider idempotency, out-of-order status event.

## Existing source inspection and blockers

- `docs/implementation/sql/ORDER_MANAGEMENT_WORKFLOWS_DRAFT.sql` on `staging` is explicitly labelled DESIGN DRAFT ONLY and ends in `ROLLBACK`; it must not be treated as a deployable migration.
- That draft contains a malformed fragment in the notification-attempt table definition (the `attempt_number` declaration is interrupted by the order-number sequence DDL). It also does not provide a complete atomic slot-reservation/failover implementation.
- The draft's unified queue is service-role-only; the eventual API/Edge Function adapter must authenticate the user and pass a server-verified actor identity. Do not expose service-role credentials to browser code.
- PR #284 is the existing Order Management owner for cancellation/refund. Extend/reconcile that owner rather than creating a duplicate domain PR. Its own acceptance gates remain mandatory.
- Existing staging records/counts and CI results are not positive-path E6 evidence.

## Acceptance and merge order (deferred by explicit instruction)

1. Complete source implementation and focused unit/contract tests.
2. Disposable PostgreSQL/Supabase migration replay and pgTAP/RLS/ACL checks on exact candidate HEAD.
3. Exact-head Edge/API tests and authenticated staging browser E2E for queue, checkout/capacity/failover, timeline, cancellation/refund and notification preferences/outbox.
4. Verify P01–P09 tenant/branch isolation and no service-role exposure.
5. Review and consolidate into the existing Order Management domain owner PR.
6. Only after all prior checks pass: migration provenance/source-history reconciliation, approved staging migration application, post-apply DB reconciliation, then merge/acceptance decision.

## Other domain inventories not yet recovered

The current supplied context contains the counts but not the canonical Feature IDs/names for Kitchen & Production (7), Menu & Recipe (7), Inventory & Warehouse (9), Branch Operations (2), Finance & Accounting (4), and Admin & Access Control (8). Do not invent names or map unrelated features to fill these slots. Recover the exact IDs/names from the canonical 189-feature matrix and PRD evidence ledger before implementing those domains.

## Baseline arithmetic discrepancy to resolve

The supplied group counts total 44 (7+7+7+9+2+4+8), not 49. An earlier backlog index lists four Branch Operations features, which would total 46. The five remaining records must be recovered from the authoritative 49-GAP snapshot; do not fabricate or silently drop them.
