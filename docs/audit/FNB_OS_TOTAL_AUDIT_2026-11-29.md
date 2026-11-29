# D’Lice FnB OS — Total Audit & Implementation Update
**Audit date:** 29 November 2026 (Asia/Jakarta)  
**Repository:** dlice8888/dlice-landing-page  
**Implementation candidate:** PR #164, branch `feat/executive-pos-order-workflows-20261128`, exact head `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`  
**Audit branch:** `audit/live-fnb-os-total-20261129`  
**Supabase staging:** `dlice-staging` / `higoadrzxnhzbbwhdbmh`  
**Vercel project:** `dlice-landing-page` / `prj_A7097nEdgzi54NQRJ9NK2h2fxPLw`

## 1. Executive result

The user-provided current baseline is 189 features: 145 PARTIAL, 39 NOT VERIFIED, 5 BLOCKED, 0 DONE. This report preserves that baseline until the 189-row feature-ID crosswalk proves which of the 39 NOT VERIFIED items map to each implementation ticket. A domain-level count alone is not enough to reclassify individual features.

PR #164 contains source-level implementation for tickets T01–T39 across Executive, POS, Order, Kitchen/Production, Menu/Recipe and Inventory. On exact head `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`, GitHub Actions reported success for Free quality checks, disposable local Supabase migration replay, Free CRM disposable replay, KDS offline contracts, CORS probes, Procurement requisition/receiving contracts and stock-transfer same-tenant boundary. This is implementation/test evidence, not staging workflow acceptance.

The T01–T39 batch is provisionally scored **52.5% source-stage progress**, using the project's six evidence weights: code/UI 20/20 (source modules and ERP panels are present), database 10/20 (candidate migrations and disposable replay exist, but staging migration/RPC proof is absent), authorization 7.5/15 (server-side scope checks and contracts exist, but authenticated staging proof is absent), automated tests 15/15 (exact-head checks pass), E2E workflow 0/20, reconciliation/observability 0/10. This is a batch-level provisional score; feature-specific scores must be calculated from each feature's own evidence rows. No T01–T39 feature is DONE.

## 2. Updated 18-domain register — current baseline retained pending feature-ID crosswalk

| Domain | Total | Partial | Not verified | Blocked |
|---|---:|---:|---:|---:|
| Executive Command Center | 10 | 7 | 2 | 1 |
| POS & Checkout | 13 | 12 | 1 | 0 |
| Order Management | 10 | 8 | 2 | 0 |
| Kitchen & Production | 10 | 7 | 2 | 1 |
| Menu & Recipe | 11 | 7 | 3 | 1 |
| Inventory & Warehouse | 12 | 10 | 2 | 0 |
| Procurement & Supplier | 10 | 7 | 3 | 0 |
| Branch Operations | 10 | 4 | 5 | 1 |
| Delivery & Fulfillment | 8 | 8 | 0 | 0 |
| CRM & Loyalty | 9 | 6 | 3 | 0 |
| Finance & Accounting | 12 | 9 | 2 | 1 |
| HR & Workforce | 9 | 7 | 2 | 0 |
| Franchise & Expansion | 8 | 8 | 0 | 0 |
| BI & Analytics | 10 | 7 | 3 | 0 |
| Admin & Access Control | 10 | 8 | 2 | 0 |
| SaaS Tenant Management | 8 | 7 | 1 | 0 |
| Integrations & Automation | 9 | 6 | 3 | 0 |
| Quality, Compliance & Security | 20 | 17 | 3 | 0 |
| **TOTAL** | **189** | **145** | **39** | **5** |

Reconciliation: 145 + 39 + 5 = 189. Status reclassification must occur per stable PRD Feature ID, not by moving whole ticket counts or assuming one ticket equals one feature.

## 3. Updated scoring-priority register

The user's priority list omitted BI & Analytics; it is restored below so the priority table covers all 18 domains. Existing scores are retained; T01–T39 receive the provisional batch score above but are not added to feature-level assessed counts until their exact feature IDs are mapped.

| Priority | Domain | Assessed | Average score | Not yet assessed |
|---|---|---:|---:|---:|
| P0 | Quality, Compliance & Security | 3/20 | 38% | 17 |
| P1 | Inventory & Warehouse | 2/12 | 38% | 10 |
| P1 | Finance & Accounting | 3/12 | 38% | 9 |
| P0 | Executive Command Center | 2/10 | 38% | 8 |
| P1 | Order Management | 2/10 | 38% | 8 |
| P1 | Delivery & Fulfillment | 0/8 | — | 8 |
| P1 | Franchise & Expansion | 0/8 | — | 8 |
| P1 | Admin & Access Control | 2/10 | 38% | 8 |
| P1 | Kitchen & Production | 3/10 | 38% | 7 |
| P1 | Menu & Recipe | 4/11 | 35.5% | 7 |
| P1 | Procurement & Supplier | 3/10 | 33% | 7 |
| P1 | POS & Checkout | 6/13 | 62.2% | 7 |
| P1 | HR & Workforce | 3/9 | 43% | 6 |
| P1 | Integrations & Automation | 3/9 | 38% | 6 |
| P1 | SaaS Tenant Management | 3/8 | 42% | 5 |
| P1 | Branch Operations | 6/10 | 33.8% | 4 |
| P1 | CRM & Loyalty | 5/9 | 41% | 4 |
| P1 | BI & Analytics | 3/10 | 38% | 7 |

The priority order for implementation is driven by unproven count and risk, while the assessed average is not a domain completion percentage. Do not average unscored features as zero or treat a domain average as full coverage.

## 4. Live GitHub evidence

- Repository is accessible; default branch is `main`.
- PR #164 is OPEN / DRAFT / unmerged. Exact head: `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`.
- PR #143 is OPEN / unmerged; POS source acceptance is not DONE.
- PR #167 is OPEN / DRAFT. Its PR-triggered validation runs succeeded, but the `apply-pr164-migrations` job was SKIPPED and the `executive-approval-e6` job was SKIPPED. Those runs did not apply staging migrations or create an approval transaction.
- PR #164 exact-head successful workflows include Free quality checks, disposable local migration replay, Free CRM replay, KDS offline contract tests, Procurement requisition/receiving contracts, CORS probes and stock-transfer tenant-boundary contracts.
- No merge, auto-merge, force push or production release is performed by this audit.

## 5. Live Supabase evidence

Read-only inspection of `higoadrzxnhzbbwhdbmh`:
- Project: `dlice-staging`, ACTIVE_HEALTHY, PostgreSQL 17.11, region `ap-southeast-1`.
- 146 public base tables; all 146 have RLS enabled.
- 161 public functions; 0 public views.
- Applied migration history ends at `20261128083515`; the T01/T02 and newer T03–T39 candidate migration versions are not present in the live history.
- `dlice-orders` Edge Function is ACTIVE version 76 with `verify_jwt=false`; request-level JWT verification and action-level tenant/branch authorization must remain independently proven.
- POS source rows: 7 sales, 7 KDS tickets; 0 tender rows, 0 refund records, 0 settlement rows, 0 Finance journal entries.
- CRM customers: 0; HR employee records: 0; Delivery dispatches: 0; Franchise applications: 0.
- Security Advisor: one warning, leaked-password protection disabled.
- Performance Advisor: 168 unindexed-FK findings. Each finding needs FK/index/query-plan review; no blanket index creation or mass deletion.

146/146 RLS-enabled tables prove that RLS is switched on, not that policies are correct. The 161-function count does not prove adapter parity or function-level business correctness.

## 6. Live Vercel evidence

- Project `dlice-landing-page` is available; SSO protection is enabled.
- Latest project deployment is READY, but the latest deployment is associated with the Executive Approval harness branch, not PR #164's exact head.
- Branch-filtered previews for PR #164 show READY deployments for earlier commits (latest observed `71c144d46f6918808ea6aa7d77554857efde195a`), not the exact head `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`.
- READY proves build/deployment status only; it does not prove authenticated browser workflow, tenant isolation, or E6 reconciliation.

## 7. T01 — D01-F02 Live sales monitor

**Source implementation present:** `src/executive-sales-monitor.mjs`, Supabase Executive sales adapter, ERP `executiveView` panel in `erp.html`, candidate migration `20261128101500_executive_sales_monitor.sql`, and contract coverage.

**Implemented in source:** day/week/month period validation; branch-local timezone and cutoff handling; immutable payment-recognition/business-date provenance; versioned sales formula; gross/discount/refund/net/settlement aggregates; duplicate source-row detection; POS/tender/settlement/Finance parity guards; safe-integer checks; UI filters, summary metrics, daily breakdown and source-transaction list.

**Remaining gaps:**
1. Candidate migration is not applied to staging; its RPCs/tables are absent from the live migration ledger/schema.
2. No positive staging data fixture proves sales + discount + refund + settlement + journal parity.
3. No E6 comparison between daily/weekly/monthly snapshots and source transactions.
4. WIB/WITA/WIT and cutoff boundary acceptance must run against persisted branch timezone/policy data.
5. Owner, regional/area and branch-manager authorization must be tested with real authenticated sessions; caller-provided branch IDs must never grant scope.
6. ERP browser drill-down from company/region/branch/shift to source transaction remains unverified.
7. Alerting/target/branch-ranking collectors and 150-branch completeness remain separate integration gaps.

**Completion gate:** apply reviewed migration only during the approved staging window, deploy matching Edge Function source if required, run authenticated branch/tenant tests, then reconcile all period aggregates to source transactions. No DONE before E6.

## 8. T02 — D01-F07 Approval center

**Source implementation present:** `src/executive-approval-center.mjs`, approval adapter, ERP unified approval panel in `erp.html`, candidate migration `20261128102000_executive_approval_center.sql`, and contract coverage.

**Implemented in source:** unified source-entity references; pending inbox ordering; claim/decision orchestration; expiry; delegation; stale version checks; self-approval rejection; amount/category/branch policy checks; decision history and audit intent; ERP approval inbox, claim/review, decision and history controls.

**Remaining gaps:**
1. Approval schema/RPC migration is not applied to staging; live RPC preflight did not find the expected T01/T02 functions.
2. Procurement, Finance, HR and Branch Ops source transitions need migration-level dependency and row-lock review.
3. Real delegated approver, expired approval, stale version, duplicate decision and race-condition tests remain outstanding.
4. A real staging approval must change the source requisition/entity exactly once, produce one decision-history row, and produce linked Executive + source-domain audit events.
5. Approval UI detail/evidence and history need authenticated browser acceptance.
6. PR #167 currently validates only its harness on pull_request; both mutation jobs were skipped in the observed runs.

**Completion gate:** run the manually gated workflow on `staging` only after the required reviewed harness is available and the explicit mutation confirmation is supplied; reconcile source entity, decision history and both audit records. No DONE before E6.

## 9. T03–T39 source batch

PR #164 includes source modules, adapters, SQL candidates and contract coverage for:
- POS shift, cart, order type, payment, refund/void, cash drawer and independent order/payment/fulfillment state.
- Unified order queue, availability/cutoff, capacity routing, business order number, timeline, cancellation/history and notifications.
- KDS station board, prep SLA, ticket lifecycle/handover, yield/costing, prep planning, production consumption and production-mode routing.
- Product catalog, branch availability, pricing precedence, nested BOM, recipe versioning, stock-aware availability and recipe change/rollout.
- Inventory balance, movement ledger, warehouse hierarchy, UOM, stock buckets, reorder planning, cycle count, adjustment approval and PO/GRN reconciliation.

**Cross-domain gaps remain:** candidate migrations not applied to staging; Kitchen/Production and Menu/Recipe must be checked against authoritative tenant product/recipe scope and every adapter RPC; POS provider/card payment needs provider-specific signature, durable intent/webhook schema and settlement E2E; no authenticated tenant A/B + branch A/B workflow has been proven for this batch; browser/device acceptance and per-ticket E6 reconciliation are not proven.

## 10. Cross-platform remediation order

1. Complete a stable Feature ID → ticket → PR → file/blob → migration → RPC → RLS/ACL → test → workflow → staging runtime → E6 crosswalk for all 189 features. Resolve stale/inconsistent audit documents before changing status totals.
2. Keep all 39 user-baseline NOT VERIFIED items as priority. Move each to PARTIAL only when its exact Feature ID has a concrete implementation artifact; do not move a domain aggregate by assumption.
3. Review PR164 migrations in dependency order, including FK/composite tenant constraints, RLS/force-RLS, function ACL, rollback and migration history parity. Do not apply candidate migrations merely because local replay passes.
4. Complete T01/T02 source/UI integration and exact RPC parity, then run authenticated staging acceptance with explicit staging-only confirmation.
5. Complete T03–T39 one workflow at a time; reconcile each source transaction to its downstream ledgers.
6. Resolve leaked-password protection through Auth settings and triage 168 unindexed FKs using actual FK definitions and query plans.
7. Obtain an exact-head Vercel Preview for PR164, then run protected browser/device acceptance; production remains audit-only.
8. Preserve `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`. No auto-merge, force push, production mutation, or release.

## 11. Acceptance and status semantics

- PARTIAL means a specific implementation has started; show feature-specific weighted progress and all remaining gaps.
- NOT VERIFIED means no reliable implementation-start evidence is linked to that feature ID; it remains the highest priority for starting work.
- BLOCKED means an explicit prerequisite prevents valid acceptance; record the owner/action needed to unblock it.
- DONE requires 100% across code/UI, database, authorization, automated tests, E2E workflow and reconciliation/observability, with exact-head and staging evidence. No skipped, blocked, or unexecuted acceptance may be counted as PASS.
- A passing contract suite, migration replay, RLS-enabled table count, PR merge, or Vercel READY deployment alone never establishes DONE.

Release flags remain false. Production remains audit-only.


## 12. Additional read-only checks — 29 November 2026

### Owner Auth metadata refresh
A fresh aggregate query against Supabase Auth returned:
- Auth users: 4
- Users with `app_metadata.platform_owner` as JSON boolean `true`: 1
- Users with a `platform_owner` claim: 1
- Owner/tenant_owner role profiles: 1
- Active tenant memberships: 3

This updates the stale 28 November narrative that reported zero Owner metadata claims. The metadata prerequisite now has positive database evidence. The server-side `DLICE_PLATFORM_OWNER_USER_IDS` allowlist UUID match and a fresh authenticated session/action preflight remain unverified; the skipped PR #167 E6 job does not establish either. Do not change Auth metadata through SQL.

### Canonical PRD ledger discrepancy
Three different status snapshots currently coexist:
- User's latest requested baseline: 145 PARTIAL / 39 NOT VERIFIED / 5 BLOCKED / 0 DONE.
- `docs/audit/PRD_FEATURE_EVIDENCE_LEDGER_20261126.json`: source counts 123 PARTIAL / 65 NOT VERIFIED / 1 BLOCKED / 0 DONE (generated 28 November; crosswalk marked first-pass review required).
- `docs/audit/LIVE_STAGING_PRD_RECONCILIATION_20261128.md`: reports 188 PARTIAL / 0 NOT VERIFIED / 1 BLOCKED / 0 DONE.

These snapshots are not interchangeable and do not reconcile to the user's latest baseline. The canonical 189-row feature-ID ledger must be regenerated from one agreed source and evidence crosswalk before changing the 145/39/5 status totals. The 18-domain baseline above therefore remains explicitly marked as the user-provided starting register, not as a false claim that all 39 have already been reclassified.
