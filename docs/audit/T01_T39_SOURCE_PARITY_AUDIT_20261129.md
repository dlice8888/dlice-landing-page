# PR #164 — T01–T39 source, RPC, migration and exact-head audit
**Audit date:** 2026-11-29 (Asia/Jakarta)  
**Historical audited PR head:** `94221eb6d3d54fc6dc2af09aced7be7ce80619bd` (superseded by exact-head update below)  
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


## 8. Superseding exact-head update — 2026-11-29

**Current PR #164 head:** `5f19331fb499f33cf55009e543313198e937d939`  
**PR state:** open, draft, unmerged; base `staging` at `692e209ccdf8e0853f17e53769e32cb33c5035a4`.

All eight PR-triggered workflows on this exact head completed successfully:

| Workflow | Run ID | Result |
|---|---:|---|
| Staging runtime CORS probes | 46233288737 | PASS |
| Staging Kitchen KDS Offline Contract Tests | 46233288750 | PASS |
| Procurement receiving contract | 46233288777 | PASS |
| Procurement requisition contract | 46233288739 | PASS |
| Free quality checks | 46233288771 | PASS |
| Stock transfer same-tenant boundary | 46233288769 | PASS |
| Disposable local Supabase migration replay | 46233288744 | PASS |
| Free CRM disposable database replay | 46233288730 | PASS |

The disposable replay applied all repository migrations to a disposable local Supabase database. The database test run completed **19 pgTAP files / 1,685 assertions — PASS**. In particular, `menu_recipe_kitchen_rpc_parity.test.sql` passed after its plan was increased to 42 assertions. This remains disposable CI evidence, not shared staging application or business E6.

### Updated adapter/RPC parity count

The exact-head adapter scan covers 58 unique RPC calls across the Executive, POS, Order, Menu/Recipe and Kitchen/Production adapters. The 10 official migrations in the PR source set (including the POS checkout lifecycle migration) provide 38 matching adapter RPC declarations. **20 adapter RPCs still lack a matching official migration declaration in this PR source set:**

- POS provider/payment/settlement/refund/void: `pos_create_payment_intent_atomic`, `pos_record_tender_atomic`, `pos_apply_provider_event_atomic`, `pos_reconcile_settlement_atomic`, `pos_request_refund_atomic`, `pos_decide_refund_atomic`, `pos_process_refund_atomic`, `pos_void_sale_atomic`.
- Order Management: `list_unified_order_queue`, `quote_order_availability`, `reserve_order_branch`, `release_order_branch_capacity`, `generate_business_order_number`, `append_order_timeline_event`, `list_order_timeline`, `get_customer_order_history_by_token`, `cancel_order_with_compensations`, `claim_order_notification_outbox`, `complete_order_notification_attempt`, `record_order_notification_failure`.

The Order Management design drafts do declare those 12 function names, but they are not versioned migrations. Two draft signatures do not match the adapter payloads: `generate_business_order_number` and `list_order_timeline` omit `p_actor_user_id`. Additional draft issues found: `order_business_number_sequences` is created after the RLS loop and receives no RLS/ACL; append-only timeline/notification-attempt tables receive UPDATE grants; order cancellation releases reservation rows but does not decrement the product/slot capacity counters; release is not protected against repeated slot decrements; route/availability checks do not require active tenant catalog and branch availability; the routing path writes `staff_assignment` for an automated postal-code route; and the cancellation function marks a paid order cancellation as refund-requested without invoking a persisted refund record/compensation workflow. These drafts must not be promoted unchanged.

### Kitchen/Production source corrections on the current head

The source-only patch at this head:
- requires `p_effective_date date` for recipe costing and passes it from the adapter;
- validates the ISO date in the domain service;
- selects active root and child BOM versions effective on the requested date;
- resolves UOM conversions and inventory costs using that same date instead of `current_date`;
- rejects missing effective child BOM versions, BOM cycles and nesting deeper than 16 rather than silently truncating;
- checks active `tenant_recipe_scopes` membership in the production output trigger;
- updates the Kitchen adapter contract to read the official migrations instead of design drafts.

### Ticket and file/blob crosswalk

The companion JSON now records:
- 124 Feature ID rows with candidate PR references, 65 without, 16 unique candidate PRs and 159 PR-reference occurrences;
- exact head SHA and selected source/migration/test blob SHA manifests for the 16 candidate PRs;
- all 39 T01–T39 source module blob SHAs and 39 contract-test blob SHAs;
- exact PR #164 UI, adapter and official migration blob SHAs;
- explicit missing/unspecified markers for T06/T07, T10–T16 and T31–T39.

This is a substantial first blob-level pass, not a claim that every changed file in all 16 PRs has been fetched. Remaining PR files and feature-specific lineage from each of the 124 rows still need to be mapped to their exact migration/RPC/ACL/RLS/test/CI/runtime/E6 evidence.

## 9. Current acceptance disposition

- Exact-head automated CI: **8/8 PASS**.
- Disposable repository migration replay and database contract tests: **PASS; 19 files / 1,685 assertions**.
- Menu/Recipe adapter-to-official-migration RPC parity: **9/9**.
- Kitchen/Production adapter-to-official-migration RPC parity: **9/9**.
- POS provider/card/refund/settlement RPC parity: **GAP — 8 RPCs**.
- Order Management official RPC migration parity: **GAP — 12 RPCs; drafts are not safe to promote unchanged**.
- T31–T39 Inventory/Warehouse database adapter/migration lineage: **GAP / NOT SPECIFIED**.
- Shared staging migration: **NOT RUN**.
- Tenant A/B and branch A/B authenticated staging E2E: **NOT RUN**.
- Browser/device POS E2E and final POS/Finance/stock/KDS/receipt/audit reconciliation: **NOT RUN**.
- E6: **NOT PROVEN for all 39 tickets**.
- PR #164 remains open draft and unmerged. Both release flags remain false.


## 10. POS fail-closed and shared-staging schema evidence — 2026-11-29

PR #164 moved from the previously validated head `5f19331fb499f33cf55009e543313198e937d939` to current head `22a38cb13cf012bbf1ded7bf8ccd814b7991f2c5`. The prior head had 8/8 PR-triggered workflows PASS and disposable replay PASS (19 pgTAP files / 1,685 assertions). **The new current head has not yet been refreshed through CI**, so the previous PASS must not be attributed to `22a38c`.

### POS noncash/split tender safety gate

A false-paid risk was found: the current UI/Edge Function path could submit bank-transfer/QRIS or split tender to the legacy checkout RPC, which marks the sale paid without requiring a signed provider event. Source changes now:
- reject noncash checkout in the `erp-create-pos-sale` Edge Function action;
- reject split tender in that action;
- reject noncash and split tender in the offline POS sync action;
- enforce the same restrictions inside `pos_create_order_with_fulfillment_atomic` so direct RPC calls cannot bypass the Edge Function;
- disable noncash and split-tender options in `erp.html`;
- add `tests/contracts/pos-payment-provider-fail-closed.test.mjs`.

Stable fail-closed errors are `POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED` and `POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED`. Cash remains enabled. Card/QRIS/bank transfer are **not** declared complete; provider intent, signed webhook, tender, settlement and refund RPCs remain absent. No payment gateway was selected or configured.

### Read-only shared-staging schema observations

Project `higoadrzxnhzbbwhdbmh` was confirmed as staging. The schema was inspected read-only; 73 migrations are applied, latest `20261128083515`. No PR #164 migration was applied to shared staging.

| Table | Rows | Key schema observation |
|---|---:|---|
| orders | 7 | no tenant_id; all 7 branch_id values are NULL |
| payment_records | 6 | no tenant_id/branch_id; linked to orders |
| pos_sales | 7 | branch_id exists; tenant_id absent |
| pos_sale_tenders | 0 | branch_id exists; tenant_id absent; card not in payment-method constraint |
| payment_settlements | 0 | tenant_id and branch_id absent; card not in method constraint |
| payment_settlement_items | 0 | tenant_id and branch_id absent |
| refund_records | 0 | branch_id exists; tenant_id absent |
| finance_journal_entries | 0 | branch_id nullable; tenant_id absent |
| stock_movements | 30 | branch_id exists; tenant_id absent |

RLS is enabled on the inspected transaction tables. The seven legacy unassigned orders have no branch-derived tenant boundary; routing them through the current order design would be unsafe. New Edge Function order creation selects a branch before insert, but the order schema still needs explicit tenant lineage and legacy rows must remain blocked from tenant routing unless ownership is proven.

The staging dataset has no tender, settlement, refund or finance-journal rows. Therefore there is no transaction set from which to claim POS payment/refund/settlement/Finance E6 reconciliation.

### Current acceptance status

- Previous exact head `5f193`: 8/8 CI PASS; 19 pgTAP files / 1,685 assertions PASS.
- Current exact head `22a38c`: CI refresh pending.
- POS noncash/split: fail-closed source guard added; actual provider integration still GAP.
- Menu/Recipe and Kitchen/Production RPC parity: 9/9 each in official migration source.
- Order Management RPC parity: 12 draft declarations, no official migration; two adapter signature mismatches plus additional tenant/capacity/idempotency/compensation issues.
- POS payment/refund/settlement RPC parity: 8 missing official RPCs.
- T31–T39 Inventory/Warehouse: source and tests exist; adapter/migration/RLS/ledger lineage remains incomplete.
- Shared staging migration, tenant A/B and branch A/B E2E, browser/device E2E, POS reconciliation and E6: NOT RUN / NOT PROVEN.


## 11. Cross-domain adapter/RPC parity and security snapshot — 2026-11-29

The official PR153 migration files use canonical renamed timestamps (for example `20261128025950_20261126192455_crm_loyalty_financial_close.sql`). These were fetched at the current PR164 source head and compared with the Edge Function and server adapters.

| Domain / adapter | Source RPC calls | Official migration match |
|---|---:|---:|
| CRM Edge Function | 12 | 12/12 |
| HR Edge Function | 16 | 16/16 |
| Franchise Edge Function | 11 | 11/11 |
| Procurement Supplier Edge Function | 3 | 3/3 |
| Delivery Edge Function | 5 | 5/5 |
| Delivery Supabase adapter | 10 | 10/10 |
| SaaS Edge Function | 6 | 6/6 |
| SaaS Supabase adapter | 9 | 9/9 |
| BI Edge Function | 3 | 3/3 |
| BI Supabase adapter | 6 | 6/6 |
| Branch Operations repository | 11 | 11/11 |

The direct Edge Function RPC set contains 56 unique domain RPC names and all 56 are declared in the official migrations. A separate read-only signature probe covered 148 call occurrences / 130 unique RPC names across the Edge Function and adapters. 115 existing functions were found in staging with zero required-argument name mismatches. The 15 absent staging functions are the new PR164 Executive/POS RPCs, expected to appear only after the source migration is accepted and applied.

### Additional gaps outside that matched set

- PR #146 payroll bank-statement/payment-clearing adapter has six RPC names; 0/6 exist in the official HR migration, and PR #146 adds no SQL migration.
- Finance budget/consolidation source has no dedicated Supabase adapter/RPC lineage.
- Quality SQL remains design-draft only (PR #150); no official migration.
- Inventory/Warehouse T31–T39 source modules/tests still lack dedicated adapter and new migration lineage in PR #164.
- Order Management T10–T16 still has 12 draft-only RPCs.
- POS payment/card/refund/settlement has eight missing official RPCs; the current source blocks noncash/split checkout until verified provider events exist.

### RLS and ACL

The read-only staging probe found 72 domain tables, all with RLS enabled and one policy each; none had FORCE RLS enabled. Inspected RPCs are SECURITY INVOKER; adapter-called functions are service_role-only, with anon/authenticated execution denied. Branch Operations functions have `search_path=public, pg_temp`; other inspected domain functions use empty search_path. This is a hardening review item, not a claim that tenant E2E has passed.

PR #164 current head: `d13b405c3dabd21c2289cfdd6a86acd167583dd3`. Its latest 8 workflow runs were still in progress at last check. The prior head's 8/8 PASS and 1,685 pgTAP assertions are historical evidence only.


## 12. Order Management T10–T16 draft blocker review — 2026-11-29

The current adapter actor signatures are now aligned for `generate_business_order_number` and `list_order_timeline`; those two mismatches are resolved in the draft. The SQL remains rollback-only and is not promotable. Review found nine blockers: sequence table creation occurs after its RLS loop; generate-number REVOKE/GRANT signature has the wrong arity; timeline idempotency key is unused and status writes bypass `pos_transition_order_state_atomic`; cancellation does not create a refund record or release routing capacity; route selection does not prove the order's existing branch belongs to the requested tenant; tenant catalog approval and branch availability are not checked; automated postal routing is mislabeled as staff assignment; capacity release can decrement a slot repeatedly; and quote availability omits tenant/branch catalog checks.

The current staging database has seven legacy orders with `branch_id IS NULL`; these must remain unrouteable until ownership is established. No official Order Management migration has been created or applied. This is a source blocker, not a reason to dispatch a staging workflow.


## 13. Latest PR #164 CI poll

Current exact head is `db906bf262306a898bf3372bccce4c5401aacc0c`. Six of eight PR-triggered workflows passed; disposable migration replay and CRM disposable replay were still running at last poll. No conclusion is claimed for either in-progress run. This is disposable CI only; shared staging acceptance remains unrun.


## 14. Order Management draft corrections at PR #164 head 836880

The sequence-table/RLS ordering, generate-number grant arity, timeline idempotency persistence/replay, and actor signatures are now corrected in the draft. Seven blockers remain: direct status updates bypass the atomic transition guard; cancellation has no refund record and fails to release/decrement all capacity counters; branch routing does not verify the order's existing branch tenant; catalog approval and branch availability are not enforced in route/quote; postal route source is mislabeled; and capacity release lacks an idempotent release marker. No official migration has been created.


## 15. Shared-staging POS reconciliation — read-only snapshot

Seven QA POS sales are present, all cash/paid, total IDR 700. Every sale links to one served KDS ticket and two POS stock issue movements (14 movements / quantity 420 aggregate). Eight shifts are closed. Audit log includes 7 sale-created, 8 shift-opened, 8 shift-closed and 28 KDS transition events.

Missing financial legs: 0 tender rows, 0 immutable receipt rows, 0 cash reconciliations, 0 settlement rows/items, 0 refund rows and 0 Finance journal entries. Thus the staging data proves POS-to-KDS and POS-to-stock linkage only; full POS E6 reconciliation remains NOT PROVEN.


## 16. PR #164 exact-head disposable acceptance — 836880

PR #164 head `836880c65e0615a211630d872753064cb84f71ca`: **8/8 workflows PASS**. Disposable local Supabase replay: **19 pgTAP files / 1,692 assertions PASS**. Free CRM disposable database replay also PASS. This validates the current official migration set in a disposable database; Order Management remains rollback-only draft and shared staging/browser/device/E6 acceptance remains unrun.


## 17. PR #164 tenant-permissions head advance

The PR advanced to `f04cfd7dba690f2feec0c92e95be2050a2077ff5` with new `tenant-permissions.ts` and `tenant-permissions_test.ts` files. The disposable migration replay was pending at last poll; current-head CI is not yet complete. The previous `836880` head's 8/8 PASS and 1,692 assertions are historical exact-head evidence only.


## 18. PR #164 latest moving-head status

Current head at last poll: `90548ce860e7adc7628b32e13dae996811ac4b0e`. POS fail-closed, Order Management draft and tenant-permissions blobs remain unchanged from the prior inspection. The intermediate `f04cfd` run set had five successes and three cancellations while the branch advanced; no pass is attributed to those cancelled jobs. Latest stable full acceptance remains `836880` (8/8, 19 pgTAP files / 1,692 assertions); current-head CI is pending/unobserved.
