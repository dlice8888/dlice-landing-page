# Canonical 18-Domain Workflow Ownership

**Baseline:** staging commit `025072999bc84e23d5fa2509485ab709e45fae9b`  
**Decision:** the 18 business domains below are the only canonical workflow and PR ownership domains. This registry does not claim that the existing 34 PRs or 29 Actions workflows have already been physically consolidated.

## Canonical domains

| # | Canonical domain | Canonical PR title prefix | Workflow boundary / accountable outcome |
|---:|---|---|---|
| 1 | Executive Command Center | `Executive Command Center —` | Company → region → branch → shift → transaction visibility; approvals and source-linked KPIs. |
| 2 | POS & Checkout | `POS & Checkout —` | Authenticated cashier checkout, tender allocation, receipt and idempotent offline replay. |
| 3 | Order Management | `Order Management —` | Buyer/reseller order lifecycle, cutoff/capacity, cancellation/refund and immutable timeline. |
| 4 | Kitchen & Production | `Kitchen & Production —` | KDS tickets, authorized production batches and Raw Material → WIP → Finished Goods execution. |
| 5 | Menu & Recipe | `Menu & Recipe —` | Owner-controlled catalog, versioned recipe/BOM and effective dates; confidential recipe access. |
| 6 | Inventory & Warehouse | `Inventory & Warehouse —` | Separate raw-material, WIP and finished-goods ledgers; transfers and reconciliation. |
| 7 | Procurement & Supplier | `Procurement & Supplier —` | Requisition → PO → receiving → invoice match → supplier settlement. |
| 8 | Branch Operations | `Branch Operations —` | Branch readiness, capacity, shift operations and controlled branch-level execution. |
| 9 | Delivery & Fulfillment | `Delivery & Fulfillment —` | Assignment, dispatch, delivery proof and fulfillment status transitions. |
| 10 | CRM & Loyalty | `CRM & Loyalty —` | Customer identity, consent, loyalty accrual/redemption and customer service history. |
| 11 | Finance & Accounting | `Finance & Accounting —` | Payment/receipt/settlement ledger, journals, fiscal periods and close/reconciliation. |
| 12 | HR & Workforce | `HR & Workforce —` | Employee records, onboarding, job position, branch membership and least-privilege access. |
| 13 | Franchise & Expansion | `Franchise & Expansion —` | Franchise qualification, approval, launch readiness and expansion lifecycle. |
| 14 | BI & Analytics | `BI & Analytics —` | Governed metrics, lineage, dimensional reporting and reconciled analytics. |
| 15 | Admin & Access Control | `Admin & Access Control —` | Owner/admin controls, role/scope/action permissions, audited security operations. |
| 16 | SaaS Tenant Management | `SaaS Tenant Management —` | Tenant lifecycle, tenant/branch isolation, membership and platform-owner boundaries. |
| 17 | Integrations & Automation | `Integrations & Automation —` | External adapters, webhook idempotency, retries, observability and failure recovery. |
| 18 | Quality / Compliance / Security | `Quality / Compliance / Security —` | Food safety, recall/CAPA, security contracts, RLS/ACL and release-gate evidence. |

## Three mandatory vertical acceptance journeys

These are cross-domain acceptance journeys, not additional business domains or permanent PR owners. Their code changes remain owned by the canonical domain PRs above.

### A. Standard Buyer — catalog to reconciled Order-to-Cash
1. Public landing page reads the active Owner-managed catalog and branch availability.
2. Server resolves the Standard buyer price; browser-supplied prices are never authoritative.
3. Order creation persists immutable item price, quantity, discount and policy-version snapshots.
4. Payment provider/webhook is idempotent; payment, receipt and settlement states remain distinct.
5. Fulfillment is assigned and completed before the configured stock/production accounting effects.
6. Finance ledger/journal reconciles to the order, tender, receipt and settlement.

### B. Reseller — operational order to reconciled settlement
1. Authenticated reseller membership and tenant/branch scope are checked server-side.
2. Server enforces the approved H-2 business cutoff and effective reseller price tier.
3. Reseller sales order/items/snapshots/events are separate from supplier procurement POs.
4. Bank transfer/static QRIS proof submission is atomic and retry-safe; HQ approval is segregated.
5. Fulfillment, receipt and settlement transitions are audited and idempotent.
6. Finance reconciles reseller order, payment evidence, approval and settlement.

**Open business decision:** H-2 interpretation must be explicitly resolved before release (close on entering H-2 versus accept through H-2 until H-1). Do not infer or silently choose it.

### C. Owner & Workforce — onboarding to effective permissions
1. Platform Owner/tenant Owner identity is authenticated and scoped to the intended tenant.
2. Employee record, job position, tenant, branch and membership are created through audited server-side actions.
3. Job title alone grants no permission; role, scope and action grants are explicit and least-privilege.
4. Cross-tenant and cross-branch negative tests prove fail-closed behavior.
5. Authenticated browser E2E proves the intended employee can perform allowed actions and is denied forbidden actions.
6. Database evidence reconciles employee, membership, permission grants, audit events and actor identity.

## Definition of E6

A journey is **DONE / E6** only when all of the following evidence is attached to the exact tested staging HEAD:
- authenticated browser E2E with real staging identities and explicit mutation authorization;
- positive and negative tenant/branch/RLS/ACL tests (no skipped or blocked test counted as PASS);
- persisted transaction and state-transition evidence;
- immutable price/policy or authorization snapshots where applicable;
- payment/receipt/fulfillment/stock/Finance reconciliation appropriate to the journey;
- reproducible workflow run and retained evidence artifact;
- issue updated with commit SHA, run URL, artifact, query/reconciliation result and residual gaps.

PR merge, migration replay, unit/contract tests, Vercel READY, a rendered page or a successful HTTP smoke test alone is not E6.

## PR and workflow consolidation rules

1. Keep at most one active implementation PR per canonical domain. PR titles must use the exact canonical prefix above.
2. The existing PRs are source material, not a target merge quota. For each PR, record its changed paths, migration dependencies, tests, runtime dependencies and disposition: absorb, supersede, close as duplicate, or retain as a narrowly scoped prerequisite.
3. Shared tests and migrations are attached to the owning domain PR; do not create permanent extra PR streams for the same business workflow. Cross-domain changes require explicit dependency links and one accountable owner.
4. Consolidate the 29 Actions workflows only after each job's triggers, permissions, concurrency, protected environments, secrets, artifacts, required-check context and manual mutation gates are mapped. Reusable workflows are preferred where they preserve those contracts.
5. Do not delete a workflow until its replacement has run successfully against the exact staging HEAD and its required-check names and protection semantics are preserved.
6. No auto-merge, force-push, production mutation, service-role exposure, weakened RLS/security gate, or manual edit to `schema_migrations`.
7. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until the complete required evidence passes.

## Current reconciliation baseline (not a release claim)

- Five canonical migration sources have previously been matched to their recorded staging migration versions; they must not be re-applied merely to recreate provenance.
- The six later Finance/AP history records are a separate migration batch and must not be conflated with those five.
- At the baseline above, staging data checks showed: 0 customer price policies, 0 reseller sales orders, 0 HR employee records, 7 orders, all 7 unassigned for fulfillment, and 5 without receipt snapshots.
- Consequently, Buyer, Reseller and Owner/Workforce remain **NOT E6** until their respective end-to-end evidence is produced.

## Required inventory ledger

Maintain one auditable row per existing PR and workflow with:
- current ID/name and URL;
- canonical domain owner;
- changed paths and migration versions;
- trigger, permissions, secrets/environment and concurrency (for workflows);
- checks/artifacts and exact tested HEAD;
- dependency/duplicate relationship;
- final disposition and replacement reference.

Do not report the 34-PR / 29-workflow consolidation complete until every source item has a disposition and all retained canonical workflows have passed their preserved acceptance contracts.
