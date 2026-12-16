# Order Management — implementation contract and readiness

Date: 2026-12-14
Target line: `staging`
Implementation owner: PR #284 — `forward/order-cancellation-refund-lifecycle-20261212`
Candidate HEAD: `69a153132337cf2d086e8056d4de95a503db5034`
Status: `SOURCE IMPLEMENTATION IN PROGRESS — NOT MERGED / NOT APPLIED TO SHARED STAGING`

## Current implementation evidence (2026-12-14)

- Order Queue: authenticated Edge action, explicit `orders` permission, tenant/branch checks, bounded filters, and stable keyset pagination on `(created_at, source_id)`; backward-compatible RPC overload.
- Cutoff & Branch Capacity: public checkout still uses the canonical Owner policy resolver, branch-local timezone/cutoff, product capacity and branch-product capacity locks. The exact-head disposable replay and pgTAP suite passed on the push run.
- Branch Failover: public Delivery checkout now requires a validated five-digit postal code and invokes a service-role-only wrapper. The wrapper verifies the selected primary branch is in the postal-code service area, then tries it before same-tenant active delivery branches by configured priority. Failed candidate calls are isolated in exception subtransactions; only branch-specific method, cutoff and capacity failures continue to the next candidate. Successful fallback is recorded in `order_branch_routing_decisions`. Pickup remains on the canonical checkout RPC. Authenticated staging E2E and a real fallback scenario remain required.
- Transaction Concurrency: public checkout persists a browser-generated 256-bit key for retries; server stores the hash and canonical request fingerprint, serializes with a transaction advisory lock, replays same-payload requests and rejects payload mismatch. The forward migration was rebuilt from the live staging function to preserve Owner pricing and price snapshots.
- Order Timeline: authenticated, tenant/branch-scoped timeline read action is present; existing atomic append/version/idempotency path remains the writer.
- Cancellation & Refund: existing authorized request/decision and compensation RPCs are exposed through the existing Order Management owner. Provider-confirmed refund settlement and Finance E2E remain unproven.
- Order Notifications: timeline append atomically enqueues consent-aware status events; claim worker has lease/skip-locked/retry controls. Approved external provider delivery and delivery receipt E2E are not yet proven.

### Exact-head automated validation

Candidate HEAD: `9f79120a349bf1787b6060c718abe35f63eb2f6e`.

- Free quality checks: PASS (1,268 Node contract assertions across 62 suites; 0 failures on candidate `69a153132337cf2d086e8056d4de95a503db5034`).
- Staging runtime CORS probes: PASS.
- Kitchen KDS offline contracts: PASS.
- Procurement receiving/requisition and stock-transfer boundary checks: PASS.
- Feature acceptance and Midtrans contracts: PASS.
- Pull-request-triggered exact-head disposable local Supabase migration replay: IN PROGRESS at the last status check; do not claim PASS until the run completes.

No merge, shared staging migration application, production mutation, schema_migrations edit, or release-gate change has occurred. Keep all three release gates false.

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
10. No production mutation. Shared staging migration apply, schema_migrations reconciliation, merge, and release-gate changes remain deferred until source, exact-head CI, E2E, and security acceptance are complete.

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

## Canonical inventories recovered from current staging matrix

Source: `docs/audit/FNB_OS_IMPLEMENTATION_MATRIX.json` on staging (blob `371cabbb0dd9ee9a3776588d354f59ae4d8cab0e`). These are the Feature IDs and requirement names in the matrix; they are not a claim that the features are implemented.

### Kitchen & Production — 7
- D04-F01 — KDS and kitchen order tickets
- D04-F03 — Queue priority and prep SLA
- D04-F04 — Waiting → in progress → ready → handed over
- D04-F05 — Recipes, portion/yield and waste tolerance
- D04-F06 — Prep lists and batch planning
- D04-F07 — Actual material consumption
- D04-F09 — Made-to-order vs batch production separation

### Menu & Recipe — 7
- D05-F01 — Central product catalog and categories
- D05-F02 — Per-branch availability
- D05-F03 — Central, regional and branch-specific pricing
- D05-F04 — Recipe/BOM and ingredient mapping
- D05-F06 — Recipe versions and effective dates
- D05-F09 — Availability by schedule and stock
- D05-F10 — Recipe change request → costing → approval → rollout

### Inventory & Warehouse — 9
- D06-F01 — Inventory item and branch stock
- D06-F02 — Stock movement ledger
- D06-F03 — Warehouse/storage/bin hierarchy
- D06-F04 — Purchase/use units and conversions
- D06-F06 — Available/reserved/in-transit/blocked balances
- D06-F07 — Min/max, safety stock and reorder point
- D06-F09 — Stock count/cycle count and variance adjustment
- D06-F11 — Adjustments with reasons/approvals/audit
- D06-F12 — PO receipt → stock ledger → balance reconciliation

### Branch Operations — 4 IDs in the matrix, not 2
- D08-F01 — Branch directory, status, timezone and assignments
- D08-F02 — Opening and closing checklists
- D08-F05 — SOP and work instructions
- D08-F06 — Cleanliness, equipment and safety checks

### Finance & Accounting — 4
- D11-F01 — Finance overview, expenses and approvals
- D11-F04 — AR/AP subledgers and aging
- D11-F08 — Tax and invoicing
- D11-F11 — Period close/reopen and backdated-posting controls

### Admin & Access Control — 8
- D15-F01 — User/admin profiles, role and permission actions
- D15-F02 — Branch assignments and scope enforcement
- D15-F03 — Owner/manager/no-permission/inactive identity probes
- D15-F04 — Audit logs for sensitive actions
- D15-F05 — Delegated approval policies and separation of duties
- D15-F08 — API/database deny-by-default and direct-table protection
- D15-F09 — Cross-tenant isolation
- D15-F10 — Permission changes themselves audited

## Baseline arithmetic discrepancy to resolve

The user-provided group counts total 44 (7+7+7+9+2+4+8), not 49. The canonical matrix currently has four Branch Operations IDs, not two; substituting four makes the listed total 46. Therefore three of the claimed 49 gaps are still not accounted for by these group lists. In addition, the current matrix includes D05-F10 although the earlier 7-item Menu & Recipe shortlist omitted it. Keep D05-F10 visible for reconciliation; do not silently drop it or add three guessed features. The authoritative 49-GAP snapshot/crosswalk must identify the final inclusion set before the remaining domain implementation scope is frozen.
