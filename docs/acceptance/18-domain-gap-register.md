# 18-Domain Acceptance Gap Register

**Baseline:** Staging candidate `b31f18e5a87cca82e834b465b831101dbaede4ed`, workflow run [#52564202121](https://github.com/dlice8888/dlice-landing-page/actions/runs/52564202121).  
**Status rule:** every row below is `NOT_BUILT` until a dedicated executable check is added, wired to the master workflow, and its artifact is inspected. A mapped job elsewhere does not close this gap.  
**Scope:** 19 of 144 required domain-layer cells have no direct job mapping. The current baseline has 40/40 workflow jobs mapped and 263/263 test files wired, but only 125/144 cells have direct evidence.

| Domain | Layer | Priority | Accountable role | Required acceptance evidence | Status |
|---|---|---|---|---|---|
| D01 Executive Command Center | `performance` | P1 | Owner Command Center / BI Lead | Measure KPI aggregation and alert-feed latency under representative 150-branch read load; assert p95 target, freshness lag, and bounded query count. | `NOT_BUILT` |
| D03 Order Management | `ui` | P1 | Order Management Product Owner | Add desktop and mobile browser assertions for order list, detail, lifecycle timeline, cancel/refund affordances, empty/error states, and no horizontal overflow. | `NOT_BUILT` |
| D03 Order Management | `ux` | P1 | Order Management Product Owner | Validate end-to-end operator task completion, status clarity, confirmation/error feedback, keyboard navigation, and mobile touch targets. | `NOT_BUILT` |
| D05 Menu & Recipe | `performance` | P2 | Menu & Recipe Lead | Benchmark catalog/recipe version reads and publication lookup at representative branch/catalog volume; record p95 and query budget. | `NOT_BUILT` |
| D07 Procurement & Supplier | `performance` | P1 | Procurement Product Owner | Benchmark requisition, PO, receiving, and supplier settlement queries under multi-branch workload; assert p95 and bounded row scans. | `NOT_BUILT` |
| D08 Branch Operations | `ui` | P1 | Branch Operations Product Owner | Add desktop/mobile branch setup and daily operations browser assertions: capacity, operating hours, channel readiness, daily close, error/empty states. | `NOT_BUILT` |
| D08 Branch Operations | `ux` | P1 | Branch Operations Product Owner | Validate branch-manager task flow, clear capacity/availability feedback, safe confirmation for operational changes, and accessible responsive navigation. | `NOT_BUILT` |
| D09 Delivery & Fulfillment | `ui` | P0 | Delivery & Fulfillment Product Owner | Add desktop/mobile dispatch board and proof-of-delivery UI assertions for assignment, status, evidence upload state, exception handling, and no overflow. | `NOT_BUILT` |
| D09 Delivery & Fulfillment | `ux` | P0 | Delivery & Fulfillment Product Owner | Validate dispatch-to-delivery task flow, status transitions, exception recovery, proof feedback, and role-appropriate action visibility. | `NOT_BUILT` |
| D09 Delivery & Fulfillment | `performance` | P1 | Delivery Platform Lead | Load-test dispatch queue and delivery status reads/writes in an isolated disposable environment; assert p95, concurrency and idempotency. | `NOT_BUILT` |
| D11 Finance & Accounting | `ui` | P0 | Finance Product Owner | Add desktop/mobile Finance workspace checks for settlement list/detail, reconciliation status, journal drill-down, blocked actions, and accessible error states. | `NOT_BUILT` |
| D11 Finance & Accounting | `ux` | P0 | Finance Product Owner | Validate finance-controller reconciliation workflow, explainable mismatch states, immutable evidence visibility, and safe approval/deny feedback. | `NOT_BUILT` |
| D13 Franchise & Expansion | `integrations` | P2 | Franchise Platform Lead | Add contract tests for franchise onboarding, tenant provisioning, subscription/billing handoff and failure/retry semantics using disposable tenant fixtures only. | `NOT_BUILT` |
| D13 Franchise & Expansion | `ui` | P2 | Franchise Product Owner | Add desktop/mobile franchise onboarding and branch expansion browser checks covering progress, required data, validation, and permission boundaries. | `NOT_BUILT` |
| D13 Franchise & Expansion | `ux` | P2 | Franchise Product Owner | Validate franchise-owner onboarding and expansion tasks, progress clarity, actionable validation, and role-specific information architecture. | `NOT_BUILT` |
| D14 BI & Analytics | `ui` | P1 | BI Product Owner | Add desktop/mobile dashboard checks for filters, KPI cards, drill-down, freshness labels, export states, and responsive chart/table behavior. | `NOT_BUILT` |
| D14 BI & Analytics | `ux` | P1 | BI Product Owner | Validate insight-to-action flow, metric definitions, filter persistence, empty/stale data messaging, and accessible chart alternatives. | `NOT_BUILT` |
| D15 Admin & Access Control | `performance` | P1 | Security Engineering Lead | Benchmark role/permission resolution and tenant/branch-scoped authorization checks at 150-branch concurrency; assert p95 and deny-path consistency. | `NOT_BUILT` |
| D17 Integrations & Automation | `performance` | P2 | Integration Platform Lead | Benchmark webhook/event ingestion, retry scheduling, idempotency-key lookup, and queue backlog recovery in disposable infrastructure. | `NOT_BUILT` |

## Execution order

1. **P0 Finance UI/UX and Delivery UI/UX** — these are operator-critical workflows and must not be represented by generic ERP/browser smoke checks.
2. **P1 Order and Branch UI/UX, BI UI/UX, Executive/Procurement/Admin performance, Delivery performance** — close daily operational visibility and scale-risk gaps.
3. **P2 Menu/Recipe performance, Franchise integration/UI/UX, Integrations performance** — close expansion and platform-readiness gaps.

## Closure criteria

A row may move from `NOT_BUILT` only when all of the following are true:

- A named test/check ID exists and asserts the behavior described in the acceptance evidence column.
- The test is included in the canonical test inventory and executes in the single master workflow on the exact candidate SHA.
- The matching domain-layer cell is mapped to the actual job and check ID; generic job success is insufficient.
- The run artifact contains a machine-readable PASS result and a traceable URL.
- Failure, skipped, blocked, and missing-artifact outcomes remain non-PASS.
- Performance checks run only in isolated/disposable infrastructure and report workload, concurrency, p50/p95, error rate, and thresholds.

## Safety boundaries

This register is documentation and test-planning only. It does not authorize hosted migration apply, Staging business-data writes, fixture mutation against shared Staging, release-gate changes, or Production changes. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until their independent probes pass.


## 20th acceptance item — Cookies reseller end-to-end process

| Process | Priority | Accountable role | Required acceptance evidence | Status |
|---|---|---|---|---|
| D02/D03 Cookies reseller commercial-to-finance chain | P0 | Reseller Product Owner + Finance Controller | One authenticated Staging E2E trace must prove Owner → Master Produk → Katalog → exactly 4 approved ecer prices → exactly 28 reseller quantity tiers → H-2 cutoff at 00:00 → authorized approval → immutable order-item price snapshot → payment → receipt → inventory/finished-goods effect → balanced Finance posting and audit trail. Every step must share correlation/order IDs; database reconciliation must match the immutable snapshot and ledger. | `NOT_RUN` |

This is a cross-domain process acceptance item, not a 20th unmapped domain-layer cell. The domain matrix remains 19 unmapped cells out of 144; this additional critical scenario is independently tracked so a mapped job or unit contract cannot certify the complete commercial-to-finance journey.
