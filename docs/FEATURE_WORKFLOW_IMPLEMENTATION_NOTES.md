# Feature workflow implementation notes

## Scope and release posture

This branch adds source-controlled workflow foundations and contract coverage for Executive Command Center, approval inbox, POS checkout/cash reconciliation, Order, Kitchen, Menu/Recipe, Inventory, and the eight priority domains.

These changes are **not a staging release**. No production mutation, staging migration application, merge, auto-merge, force push, or release-flag change is authorized by this work. Tenant isolation and public tenant routing release flags remain closed.

## Migration inventory

- `20261128101500_executive_sales_monitor.sql`: versioned Executive sales/KPI aggregation and Finance reconciliation source.
- `20261128102000_executive_approval_center.sql`: tenant/branch-scoped approval inbox, claims, decisions, history, and delegation primitives.
- Existing POS shift/cash and checkout migrations are extended only in source to enforce held-order and split-tender refund reconciliation guards.

## Latest source hardening — routing RPC parity

- The Order routing/availability SQL design draft now declares the `p_actor_user_id` argument consumed by `src/supabase-order-workflow-adapter.mjs` for `quote_order_availability`, `reserve_order_branch`, and `release_order_branch_capacity`.
- The three RPC ACL signatures were aligned exactly between `REVOKE` and service-role `GRANT`; quote/release enforce branch scope and reserve/release require an active tenant membership. Audit events now attribute the acting user rather than a null actor.
- Added a contract test that compares SQL function arguments and exact client-revocation/service-grant signatures. This is source-level contract evidence only; the SQL file intentionally remains a design draft ending in `ROLLBACK`, not an official migration.
- Candidate head after this change: `3498b047635c0fd56da0c5aeb5018748cc9bd9c4`. CI has not yet run for this new head. The only combined status currently visible is the external Vercel `build-rate-limit` failure; it is not a successful preview or deployment.
- Staging migration history still does not include the candidate Order routing RPCs. No staging mutation was performed.

## Required validation before any release

1. Disposable migration replay across the complete migration chain.
2. All contract and security tests, including RLS/ACL assertions.
3. Staging tenant A/B and branch A/B authenticated acceptance; Storage, browser UI, and lifecycle E2E.
4. POS reconciliation across sale totals, split tender, refunds, settlements, cash drawer, inventory movements, KDS tickets, immutable receipts, Finance journal entries, and audit events.
5. Evidence ledger for every feature from E0 through E6. No feature is DONE on source or CI evidence alone.

## Ticket coverage and evidence status

The candidate contains source modules and contract tests for the 39 requested tickets:
- T01–T02 Executive sales monitor and unified approval center.
- T03–T09 POS shifts, cart, order types, payment, refund/void, cash drawer and independent order/payment/fulfillment state.
- T10–T16 unified order queue, availability, routing, business numbering, timeline, cancellation/history and notifications.
- T17–T23 KDS, prep SLA, kitchen lifecycle, recipe yield/costing, prep planning, batch consumption and production mode.
- T24–T30 product catalog, branch availability, pricing, BOM, recipe versioning, stock availability and recipe change rollout.
- T31–T39 inventory balance, movement ledger, warehouse/bin, UOM, stock buckets, reorder, cycle count, adjustments and procurement receiving reconciliation.

All 39 remain **PARTIAL** until each database contract, authenticated tenant/branch runtime workflow, browser/device acceptance and feature-specific E6 reconciliation is evidenced.

## Migration status

Official source migrations in this candidate cover Executive sales, Executive approvals, POS shift/cash, order state transitions and POS sale fulfillment types. Order Management, Kitchen/Production and Menu/Recipe SQL remain design drafts in `docs/implementation/sql`; they are not yet official migrations. Inventory modules rely partly on the existing stock transfer, count, receiving and movement foundations; full parity still requires E6 evidence.

The full repository disposable local Supabase migration replay **passed** on candidate commit `207314a2f835660d6d8fdb45dfa719818b6fa241`. The Free quality-check workflow also **passed**, including the full contract suite. This is source and disposable-database evidence only; it does not prove that the migrations were applied to staging or that staging workflows passed.

## Remaining acceptance gates

1. Promote the reviewed Order, Kitchen/Production and Menu/Recipe SQL designs into official migrations after dependency, RLS, FK, function ACL and rollback review.
2. Run authenticated staging tenant A/B and branch A/B workflows.
3. Run browser/device acceptance for Executive, POS, Order, Kitchen, Menu and Inventory workflows.
4. Reconcile POS sale, tender allocation, refund, settlement, cash drawer, stock movements, KDS tickets, immutable receipt, Finance journals and audit events through E6.

No production mutation, staging migration application, merge, auto-merge, force push, or release-flag change has been performed. `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain closed.


## Current verified state — 2026-11-29, exact PR head `b45120f5cffd70a0c70469dc77724d99b4f98594`

### Official Menu/Recipe and Kitchen/Production migrations

The PR now contains two official, transaction-wrapped migrations (not rollback-terminated design drafts):

- `supabase/migrations/20261129050000_menu_recipe_workflows.sql`
- `supabase/migrations/20261129051000_kitchen_production_workflows.sql`

The Menu/Recipe adapter has 9 RPC calls and the official migration declares all 9. The Kitchen/Production adapter has 9 RPC calls and the official migration declares all 9. An independent source comparison at this exact head verified exact SQL parameter-name parity for all 18 adapter calls.

The migrations include tenant/branch-scoped relations, composite foreign keys for prep-plan/item/reservation and batch-output reservation links, RLS/forced-RLS loops over all new tables, explicit function EXECUTE revocations and service-role grants, and idempotency constraints. A production output trigger function is explicitly revoked from PUBLIC/anon/authenticated after the database ACL test identified the default function EXECUTE grant.

### Exact-head disposable database evidence

At the exact head above:

- Disposable local Supabase migration replay completed **successfully** (workflow run `46195123248`, job `141134470853`).
- The workflow applied the complete repository migration chain, then ran `supabase test db`.
- All 19 pgTAP files passed: **1,678 assertions, zero failures**.
- `supabase/tests/menu_recipe_kitchen_rpc_parity.test.sql` passed; it checks all 18 RPC signatures, forced RLS on key tables, tenant/branch composite FK constraints, branch-scoped idempotency, service-role execute grants, and denial of anon/authenticated execution.
- Free quality checks completed successfully (workflow run `46195123254`, job `141134470884`); KDS offline, CORS, procurement, stock-transfer boundary and CRM disposable workflows also completed successfully at this head.

The SQL test file currently proves structural/ACL/FK parity, not full business-workflow E6 behavior. The successful disposable replay is not staging runtime evidence.

### Staging and remaining gates

Read-only inspection of Supabase staging project `higoadrzxnhzbbwhdbmh` confirms latest applied migration remains `20261128083515`. The new Menu/Recipe and Kitchen/Production tables and RPCs are absent from staging. No staging or production mutation has been made.

The staging tenant-isolation workflow is restricted to `refs/heads/staging` and `workflow_dispatch`; the KDS/POS/stock positive E2E is also manually dispatched on `staging` and requires explicit QA-mutation confirmation. The connected GitHub action surface available in this session can inspect runs and logs but cannot dispatch a new workflow. Therefore no authenticated staging tenant A/B + branch A/B run is claimed.

POS payment remains incomplete: the seven adapter payment/provider/settlement/refund RPCs are not implemented in an official migration; the HMAC helper is not wired to a selected provider's documented signature contract or credentials. Card remains blocked. POS/refund/settlement/cash/inventory/KDS/receipt/Finance/audit E6 reconciliation remains unproven.

No independent PR review has been recorded. Vercel reports an external `build-rate-limit` failure. PR #164 remains Draft/Open/unmerged; no staging migration or production change has occurred. Release flags remain closed.


## Executive Command Center T01/T02 — 2026-11-29 source hardening

- T01 official migration now seeds a version-1 midnight business-day policy for every existing branch and seeds the same policy for branches created later. Payment recognition retains the immutable server-side `paid_at` timestamp and the branch timezone/cutoff.
- T01 no longer fabricates tender allocations from `pos_sales.total_idr`. A sale without a tender row is a reconciliation mismatch. Non-cash tender allocations must equal matched settlement items; cash-only sales do not require a provider settlement. The KPI snapshot exposes tender and settlement reconciliation status and source-sale drill-down fields.
- T01 authorization now requires an active `tenant_memberships` row for the requested tenant even when the actor has `platform_owner=true`. Tenant owners may aggregate only their explicit tenant memberships; other users are restricted to assigned branches. This prevents platform metadata alone from granting cross-tenant visibility.
- Regional/Group-HQ filtering remains PARTIAL/BLOCKED: staging has no region hierarchy or branch-region membership relation. Regional identities are fail-closed to explicitly assigned branches; no inferred region aggregation is permitted.
- A new POS migration adds a single cash tender allocation inside `erp_create_pos_sale_idempotent`, after modifier repricing and within the same transaction. Split tender continues through its dedicated RPC. Non-cash provider confirmation remains a separate D02-F06 gap and is not treated as E6 evidence.
- T02 approval decisions lock source rows and reuse the authoritative Procurement and Payroll transition RPCs. The unified decision, source transition, and audit entries remain in one transaction. Refund and Branch Ops sources are updated conditionally and fail on stale/already-changed rows.
- Staging read-only baseline: 7 paid/refunded sales; 0 have tender rows, 0 have matched settlement items, and 0 have posted Finance journal entries. Therefore existing staging sales cannot be marked reconciled; they remain visibly incomplete until real source evidence exists.
- Staging migrations are not applied. The currently deployed `dlice-orders` runtime is version 76 and does not yet expose the T01/T02 actions from this PR branch. No staging E6 is claimed.
- PR #167 adds a separate, manually gated staging-only T02 acceptance harness. It creates one QA-only IDR 1 purchase requisition as the QA-DLICE-A Branch Manager and approves it as a distinct Tenant Owner, with no PO, payment, receiving, or stock movement. It runs only after the T01/T02 migrations and matching Edge Function are deployed to staging, and only after the user confirms the workflow input.
