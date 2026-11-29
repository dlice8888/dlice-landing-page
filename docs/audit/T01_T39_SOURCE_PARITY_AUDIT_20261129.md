# PR #164 — T01–T39 source, RPC, migration and exact-head audit
**Audit date:** 2026-11-29 (Asia/Jakarta)  
**Audited PR head:** `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`  
**Base:** `staging` at `692e209ccdf8e0853f17e53769e32cb33c5035a4`  
**Scope:** source and disposable CI evidence. No shared staging migration, Edge Function deployment, business E2E or E6 transaction is claimed.

## 1. Exact-head source footprint

GitHub compare reports the PR head is 477 commits ahead of staging and changes 138 files. The change set contains:
- 39 ticket-scoped domain modules across Executive, POS, Order, Kitchen/Production, Menu/Recipe and Inventory/Warehouse;
- Supabase adapters for Executive, approvals, sales, POS, Order, Kitchen/Production and Menu/Recipe;
- ERP UI integration in `erp.html`;
- eight source migration files relevant to the ticket batch;
- SQL/Node contract tests and a Menu/Recipe/Kitchen RPC parity pgTAP file.

This is source implementation evidence, not proof of deployed business behavior.

## 2. Exact-head automated checks

All eight PR-triggered workflow runs associated with the exact audited SHA completed successfully:

| Workflow | Run ID | Result |
|---|---:|---|
| Free quality checks | 46230168918 | PASS |
| Disposable local Supabase migration replay | 46230168871 | PASS |
| Free CRM disposable database replay | 46230168861 | PASS |
| Staging Kitchen KDS Offline Contract Tests | 46230168857 | PASS |
| Staging runtime CORS probes | 46230168876 | PASS |
| Procurement requisition contract | 46230168866 | PASS |
| Procurement receiving contract | 46230168923 | PASS |
| Stock transfer same-tenant boundary | 46230168859 | PASS |

These are exact-head automated/disposable checks. They do not replace authenticated positive staging workflows or persisted reconciliation.

## 3. Source migration inventory and parity findings

The PR diff contains these official migration files:
1. `20261128101500_executive_sales_monitor.sql`
2. `20261128102000_executive_approval_center.sql`
3. `20261128103000_pos_shift_cash_workflow.sql`
4. `20261128103500_order_state_transition_atomic.sql`
5. `20261128104000_pos_sale_fulfillment_types.sql`
6. `20261129050000_menu_recipe_workflows.sql`
7. `20261129051000_kitchen_production_workflows.sql`
8. `20261129133000_pos_single_cash_tender_allocation.sql`

The PR also retains SQL design drafts. Do not confuse a draft with one of the versioned source migrations above, and do not confuse source presence with shared staging application.

### T01 — Executive live sales monitor

- Source module: `src/executive-sales-monitor.mjs`.
- Adapter: `src/supabase-executive-sales-adapter.mjs`.
- Migration: `20261128101500_executive_sales_monitor.sql`.
- SQL inspection: 5 function declarations, 4 table declarations, 4 explicit RLS enable statements, 4 FORCE RLS statements, 6 REVOKE ALL statements and 3 EXECUTE grants.
- Migration defines branch business-day policy, a branch-local cutoff, versioned KPI metadata and snapshot/source aggregation. This is source/SQL evidence only.
- Acceptance still requires exact staged data validation for business-date boundaries, timezone, refund state, discount/gross/net, tender allocation, matched settlement, Finance journal and Owner/tenant/branch authorization. The E2E/reconciliation dimension remains unproven.

### T02 — Executive approval center

- Source module: `src/executive-approval-center.mjs`.
- Adapter: `src/supabase-executive-approval-adapter.mjs`.
- Migration: `20261128102000_executive_approval_center.sql`.
- SQL inspection: 15 function declarations, 4 table declarations, 4 explicit RLS enable statements, 4 FORCE RLS statements, 16 REVOKE ALL statements and 9 EXECUTE grants.
- Source includes unified approval request, claim/decision, expiry/delegation and source-transition audit paths.
- Acceptance still requires one real QA-only source entity, a distinct authorized approver, one atomic decision, source entity postcondition, decision history, Executive audit and source-domain audit. PR #167's manually gated staging E6 workflow has not been executed.

### T17–T23 — Kitchen & Production

- Adapter: `src/supabase-kitchen-production-adapter.mjs`.
- SQL source migration: `20261129051000_kitchen_production_workflows.sql`.
- Exact current adapter RPC set: 9 unique calls; all 9 names are declared in this migration.
- SQL contains 13 CREATE OR REPLACE declarations, 10 unique function names (some definitions are replaced later in the same migration), 12 SECURITY INVOKER declarations and one SECURITY DEFINER declaration. The extra internal helper `record_production_batch_output` is not an adapter call.
- Migration has 16 table declarations and applies RLS/ACL through a dynamic table loop; static count of the literal RLS keyword is therefore not a table-coverage count.
- The migration depends on the Menu/Recipe tenant catalog/BOM and POS branch authorization foundation. Verify exact composite FK coverage for tenant, branch, recipe, product and inventory item; do not infer tenant ownership from global `products`/`recipes`.
- Exact-head disposable replay and KDS offline contract pass. Staging KDS lifecycle, recipe-to-stock consumption and batch output reconciliation remain unproven.

### T24–T30 — Menu / Recipe

- Adapter: `src/supabase-menu-recipe-adapter.mjs`.
- SQL source migration: `20261129050000_menu_recipe_workflows.sql`.
- Exact current adapter RPC set: 9 unique calls; all 9 names are declared in this migration. This supersedes the older parity note that counted only two draft declarations and seven missing RPCs.
- Migration declares 16 tables, 9 SECURITY INVOKER RPCs, 11 REVOKE ALL statements and 9 EXECUTE grants. RLS is enabled/forced through a dynamic loop.
- Tenant catalog membership is explicit; tenant recipe scope links global recipe/product masters through composite keys. Legacy sales history is not treated as an implicit tenant catalog assignment.
- SQL parity test `supabase/tests/menu_recipe_kitchen_rpc_parity.test.sql` declares 35 pgTAP assertions and checks the 9 Menu RPC signatures plus Kitchen RPC signatures.
- Remaining acceptance: validate data backfill/approval, recursive BOM cycle handling, nested recipe version selection, UOM conversion, stock reservation, pricing precedence, independent approval and exact staged recipe-to-stock reconciliation.

### T03–T16 and T31–T39 — POS, Order and Inventory

- Source modules and adapters are present in the 138-file PR diff.
- POS and Order have official source migrations for shift/cash, state transitions and fulfillment types.
- The current PR adds `20261129133000_pos_single_cash_tender_allocation.sql`; it does not establish a complete provider/card/QRIS payment-intent, webhook signature, duplicate-event, settlement and refund compensation lifecycle. The PR description itself keeps provider-backed card acceptance open.
- Inventory modules use existing stock workflow foundations; the complete append-only ledger, dual-control adjustment, movement-to-source reconciliation and full ticket E6 acceptance are not demonstrated by the source file list alone.
- Each ticket still needs a feature-specific adapter → SQL/RPC → ACL/RLS → test → positive staging E2E → persisted reconciliation join.

## 4. Staging acceptance boundary

The PR #164 body and related PR #168 audit record explicitly report:
- PR #167 migration-apply and Executive Approval E6 manual workflows were SKIPPED / not dispatched.
- No shared staging migration application is claimed for PR #164.
- No positive Executive approval transaction is claimed.
- No full POS tender/receipt/cash/stock/KDS/Finance/audit reconciliation is claimed.
- Owner authorization preflight remains a separate dependency for the staging POS E2E; do not bypass it or weaken the Owner dual gate.

## 5. Stale parity document correction needed

`docs/RPC_PARITY_CROSSWALK_PR164.md` currently identifies audited head `d84ba70d86cf1f2657c0d5e2eebc2300487944ad` and describes Menu/Recipe and Kitchen as SQL drafts with missing RPCs. That statement is stale for PR head `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`, which contains the two official migration files above. The audit document must be refreshed to the exact head before it is used as a release gate.

## 6. Disposition

- T01–T39: source implementation and exact-head automated checks are present; all 39 remain PARTIAL.
- Menu/Recipe adapter-to-migration parity: 9/9 names present.
- Kitchen/Production adapter-to-migration parity: 9/9 names present.
- POS provider/card/settlement/refund parity: still incomplete.
- Staging migration apply: NOT RUN.
- Positive staging business E2E: NOT RUN / blocked by separate gates.
- E6 reconciliation: NOT RUN.
- No feature is DONE.

## 7. Next safe actions

1. Refresh the stale RPC parity crosswalk against exact PR head `94221eb6d3d54fc6dc2af09aced7be7ce80619bd`.
2. Inspect the eight migration files for dependency order, composite FK integrity, RLS/ACL and rollback/replay safety, including the security-definer helper in the Kitchen migration.
3. Close the POS payment provider/card RPC and settlement/refund gaps before claiming payment completion.
4. Use PR #167's manual staging migration workflow only after the protected staging secret and target guards are verified; require explicit `confirm_apply_pr164_migrations=true`.
5. Run the separately gated Executive Approval E6 only with explicit `confirm_staging_mutations=true`, then inspect the sanitized artifact and persisted source/audit postconditions.
6. Keep both tenant/public routing release flags false.
