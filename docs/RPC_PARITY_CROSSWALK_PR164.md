# PR #164 RPC parity crosswalk

**Audited ref:** `feat/executive-pos-order-workflows-20261128`  
**Historical audited head:** `d84ba70d86cf1f2657c0d5e2eebc2300487944ad` (superseded by source updates below)  
**Scope:** source/adapter/design-draft parity only. This document does not certify a migration, staging deployment, or E6 workflow.

## Executive result

| Area | Adapter calls | Official migration declarations at current source review | Result |
|---|---:|---:|---|
| Kitchen/Production | 9 | 9 in `20261129051000_kitchen_production_workflows.sql` | 9/9 adapter RPCs declared in official migration; effective-date and nested-BOM guards added in latest source patch; runtime still unproven |
| Menu/Recipe | 9 core workflow RPCs + 2 tenant-mapping helpers | 11 live staging declarations | Live catalog probe confirms all 11 functions; earlier `MISSING` rows below are superseded by the 2026-12-01 staging verification delta |
| POS payment/card | 8 POS payment/refund/settlement RPCs | 8 live staging declarations with service_role-only ACL | All 8 exist in staging; source adapter argument/return mismatches were corrected on PR #164. Exact-head contract tests passed on the pre-manifest code head; authenticated provider/settlement E2E remains unproven |
| Executive approvals | 8 inbox/claim/decision/delegation adapter RPCs | Canonical staging tables and RPCs present | PR #164's `executive_approval_requests` model is live; PR #163's separate `executive_approval_items` / `executive_approval_claim_events` model is absent and must not be integrated in parallel |

## Kitchen/Production

Adapter: `src/supabase-kitchen-production-adapter.mjs`  
Official migration: `supabase/migrations/20261129051000_kitchen_production_workflows.sql`

| RPC | SQL identity arguments | Return | Principal relations referenced by function body | Adapter caller |
|---|---|---|---|---|
| `list_kitchen_station_board` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_station_id uuid` | jsonb | kitchen_stations, kitchen_station_assignments, kitchen_tickets, kitchen_ticket_items, kitchen_ticket_station_assignments | `listKitchenStationBoardReadOnly` |
| `dispatch_kitchen_ticket_atomic` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_source_type text, p_source_id uuid, p_idempotency_key text` | jsonb | pos_sales, orders, kitchen_tickets, kitchen_ticket_items, kitchen_stations, kitchen_station_product_categories, products, kitchen_ticket_station_assignments, kitchen_ticket_events | `dispatchKitchenTicketAtomically` |
| `evaluate_kitchen_prep_sla_atomic` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_evaluated_at timestamptz, p_limit integer` | jsonb | kitchen_tickets, kitchen_ticket_items, kitchen_ticket_station_assignments, kitchen_sla_policies, kitchen_sla_escalations, admin_audit_logs | `evaluateKitchenPrepSlaAtomically` |
| `transition_kitchen_ticket_scoped` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_ticket_id uuid, p_station_id uuid, p_next_status text, p_expected_version integer, p_handover_receiver text, p_notes text, p_idempotency_key text` | jsonb | kitchen_station_assignments, kitchen_tickets, kitchen_ticket_events, kitchen_ticket_items, orders, order_status_history, admin_audit_logs | `transitionKitchenTicketAtomically` |
| `calculate_recipe_yield_cost` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_recipe_id uuid, p_recipe_version integer, p_desired_good_quantity numeric, p_waste_tolerance_percent numeric, p_effective_date date` | jsonb | recipes, tenant_recipe_scopes, recipe_bom_versions, recipe_bom_lines, inventory_uom_conversions, inventory_item_costs, tenant_inventory_catalog, inventory_items | `calculateRecipeYieldCostAtomically` |
| `create_production_prep_plan` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_service_date date, p_shift_id uuid, p_demand_reference text, p_items jsonb, p_idempotency_key text` | jsonb | pos_shifts, production_prep_plans, recipes, tenant_recipe_scopes, production_prep_plan_items, recipe_ingredients, inventory_items, inventory_uom_conversions, branch_inventory, production_prep_plan_reservations, admin_audit_logs | `createProductionPrepPlanAtomically` |
| `complete_production_batch_scoped` | `p_tenant_id uuid, p_branch_id uuid, p_batch_id uuid, p_actual_good_quantity numeric, p_waste_quantity numeric, p_actual_consumptions jsonb, p_actor_user_id uuid` | jsonb | production_batches, production_consumptions, stock_movements | `completeProductionBatchAtomically` |
| `reconcile_production_batch_ledger` | `p_tenant_id uuid, p_branch_id uuid, p_batch_id uuid` | jsonb | production_batches, branches, production_consumptions, stock_movements | `reconcileProductionBatchReadOnly` |
| `route_production_mode` | `p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_product_id uuid, p_quantity numeric, p_order_id uuid, p_idempotency_key text` | jsonb | production_mode_policies, production_jobs, production_batch_outputs | `routeProductionModeAtomically` |

**Review notes:** The 9 declarations are in the official transaction-wrapped Kitchen migration. It depends on `20261129050000_menu_recipe_workflows.sql` for `tenant_recipe_scopes`, `recipe_bom_versions`, `recipe_bom_lines`, `tenant_product_catalog`, and `tenant_inventory_catalog`, and on `20261128103000_pos_shift_cash_workflow.sql` for `pos_actor_can_access_branch()`. Filename order satisfies these dependencies. Kitchen tables use forced RLS and server-only ACLs; the production output trigger is `SECURITY DEFINER`, has a pinned empty search path, and has direct EXECUTE revoked from client roles. The latest source patch additionally checks tenant recipe membership before writing outputs, rejects BOM recursion cycles/depth overflow instead of silently truncating at depth 16, and resolves active root/child BOM, UOM conversion, and inventory cost using an explicit effective date. Exact disposable replay/pgTAP is pending on the updated head. Existing `products` and `recipes` are global in staging (neither has `tenant_id`). Tenant catalog membership is represented by `tenant_product_catalog`; the recipe scope must therefore carry both `recipe_id` and `product_id`, with composite FKs to `(recipes.id, recipes.product_id)` and `(tenant_product_catalog.tenant_id, tenant_product_catalog.product_id)`. `production_batches` and `production_consumptions` also do not all carry direct `tenant_id`; scope must be proven through branch/product relations, not assumed. `KITCHEN_PREP_MODE_DRAFT.sql` must depend on the Menu/Recipe catalog draft for this relation. Review `production_prep_plan_items` and reservations for tenant consistency across plan, recipe, product and inventory item. Review idempotency conflict behavior and whether repeated dispatch/transition calls return the original result without duplicate side effects.

**Callers:** `src/kds-station-board.mjs`, `src/kds-lifecycle.mjs`, `src/kds-prep-sla.mjs`, `src/recipe-yield-costing.mjs`, `src/production-prep-planner.mjs`, `src/production-consumption-reconciliation.mjs`, `src/production-mode-router.mjs`; exact UI/route reachability still needs runtime proof.

## Menu/Recipe

Adapter: `src/supabase-menu-recipe-adapter.mjs`  
Official migration: `supabase/migrations/20261129050000_menu_recipe_workflows.sql`

| RPC | Adapter parameter keys | SQL declaration | Result / SQL dependencies |
|---|---|---|---|
| `publish_product_catalog` | tenant, actor, version, products, categories, branch_ids | **MISSING** | No SQL return type or dependency map; requires catalog publication transaction and tenant product membership |
| `set_branch_product_availability` | tenant, branch, actor, product, available, starts_at, ends_at, reason, expected_version | Present; args: tenant uuid, branch uuid, actor uuid, product uuid, available bool, starts/ends timestamptz, reason text, expected_version integer | jsonb; tenant_product_catalog, branch_product_availability, admin_audit_logs |
| `resolve_effective_product_price` | tenant, branch, actor, product, business_at | Present; corrected in the current draft to include `p_actor_user_id uuid` and call `pos_actor_can_access_branch()` before reading tenant catalog/pricing | jsonb; branches, tenant_product_catalog, pricing_policies, pos_actor_can_access_branch. Contract test now asserts exact adapter argument keys. This is draft-level parity only, not a migration/runtime proof |
| `request_product_price_change` | tenant, actor, scope, branch, region, product, price, effective_from, reason, idempotency_key | **MISSING** | No SQL return type/dependency map; must enforce tenant-scoped product and branch/region scope, approval, versioning and idempotency |
| `save_recipe_bom` | tenant, branch, actor, recipe, version, lines, expected_version | **MISSING** | No SQL return type/dependency map; must validate recipe ownership via tenant product/branch scope and ingredient/child-recipe scope |
| `activate_recipe_version` | tenant, branch, actor, recipe, version, effective_from, expected_active_version, approval_id | **MISSING** | No SQL return type/dependency map; must enforce immutable version/effective-date and approval transition |
| `quote_menu_stock_availability` | tenant, branch, actor, service_date, items, idempotency_key | **MISSING** | No SQL return type/dependency map; must read branch stock, BOM/version and reservations without cross-tenant leakage |
| `request_recipe_change` | tenant, branch, actor, recipe, change_set, reason, idempotency_key | **MISSING** | No SQL return type/dependency map; should use recipe_change_requests and audited versioning |
| `approve_and_rollout_recipe_change` | tenant, actor, request, decision, reason, expected_version | **MISSING** | No SQL return type/dependency map; should use recipe_change_requests and recipe_change_rollout_branches with authorized approver scope |

**Callers:** `src/product-catalog-admin.mjs`, `src/branch-product-availability.mjs`, `src/pricing-policy-engine.mjs`, `src/recipe-bom-editor.mjs`, `src/recipe-version-lifecycle.mjs`, `src/menu-stock-availability.mjs`, `src/recipe-change-workflow.mjs`.

**Scope design constraint:** staging schema has no direct `tenant_id` on `recipes` and `production_batches`; `recipe_bom_lines` does carry tenant_id. Before adding or using a tenant scope, prove it through `products.tenant_id`, branch membership and the recipe-to-product relationship. Do not introduce a speculative tenant column or assume a recipe belongs to a tenant based only on caller input.

## POS payment/card and settlement

Adapter: `src/supabase-pos-workflow-adapter.mjs`; domain policy: `src/pos-payment-methods.mjs`; SQL: `docs/implementation/sql/POS_PAYMENT_METHODS_DRAFT.sql`.

| RPC | Adapter parameter keys | SQL draft implementation |
|---|---|---|
| `pos_create_payment_intent_atomic` | tenant, branch, actor, sale, idempotency_key, payment_method, provider_id | **MISSING** |
| `pos_record_tender_atomic` | tenant, branch, actor, sale, idempotency_key, payment_method, amount, verified_provider_event_id, reference | **MISSING** |
| `pos_apply_provider_event_atomic` | tenant, branch, provider, event_id, timestamp, signature_verified, payload_hash, sale, amount | **MISSING** |
| `pos_reconcile_settlement_atomic` | tenant, actor, settlement_id | **MISSING** |
| `pos_request_refund_atomic` | tenant, branch, actor, sale, idempotency_key, amount, reason, items | Not implemented in payment-method draft |
| `pos_decide_refund_atomic` | tenant, branch, actor, refund, decision, reason, expected_version | Not implemented in payment-method draft |
| `pos_process_refund_atomic` | tenant, branch, actor, refund, idempotency_key, provider_reference | Not implemented in payment-method draft |

The PR #164 official migration `20261129133000_pos_single_cash_tender_allocation.sql` records the final single cash tender after modifier repricing; it is not a provider/card lifecycle migration. The seven adapter RPC names above were not found in the eight official migrations in this PR batch. Existing legacy `payment_settlements`, `payment_settlement_items`, `refund_records`, and `erp_match_payment_settlement` are not substitutes: the settlement tables are not tenant/branch scoped and the legacy matcher only matches existing payment records or paid POS sales. Do not enable `card` or treat a verifier callback as a provider integration until the missing server-side intent, tender, signed-event inbox/deduplication, settlement allocation, refund approval/processing and compensation RPCs are implemented against the inspected legacy schema. It has no provider/terminal configuration, payment-intent persistence, webhook event table, signature verification, deduplication/replay constraint, gross/fee/net settlement matching, refund reversal linkage, or migration rollback block. The adapter's verifier hook and five-minute timestamp window are not a substitute for provider-side cryptographic verification and durable server-side event deduplication.

## Latest source corrections (2026-11-29)

- `resolve_effective_product_price` draft signature now accepts `p_actor_user_id`, validates `pos_actor_can_access_branch()`, and revokes EXECUTE using the matching five-argument identity signature. The adapter contract asserts the exact argument keys.
- `tenant_recipe_scopes` was moved to the Menu/Recipe catalog draft and now maps `(tenant_id, recipe_id, product_id)` through composite foreign keys to `recipes(id, product_id)` and `tenant_product_catalog(tenant_id, product_id)`. The prep-plan selector also joins an active tenant catalog entry. The Kitchen draft no longer creates a weaker recipe-only scope table.
- Staging confirms `products` and `recipes` are global tables without `tenant_id`; tenant ownership must come from `tenant_product_catalog`, not a nonexistent `products.tenant_id`. These remain design-draft changes pending migration/replay validation.

## Promotion gates

1. Convert each design draft to a dependency-ordered official migration; no `ROLLBACK` terminator in the promoted migration.
2. Verify every referenced table/column/constraint/function exists at that point in the migration chain. Add composite tenant-aware FKs where supported by real unique keys; do not retrofit `tenant_id` onto legacy tables without a data backfill and verified ownership mapping.
3. Add RLS policies and table grants deliberately. Verify `SECURITY INVOKER`/definer behavior, pinned empty search path for any definer function, explicit `REVOKE` from PUBLIC/anon/authenticated, and narrowly scoped grants. Service-role-only tables must not become client writable.
4. Add unique idempotency constraints and transactionally enforce replay-safe return values for every mutation RPC.
5. Add SQL tests for positive and negative tenant/branch access, FK violations, ACL matrix, stale versions, duplicate provider events, amount mismatch, rollback and migration replay.
6. Run complete disposable migration replay to success before any staging migration window.
7. Only then run authenticated staging tenant A/B and branch A/B E2E; only after that run per-ticket E6 reconciliation.
8. Keep PR #164 Draft/unmerged until independent review and all gates pass. No staging or production mutation is implied by this crosswalk.


## Staging schema verification delta (2026-11-29)

Read-only inspection of staging project `higoadrzxnhzbbwhdbmh` confirmed:

- `public.products` is global: primary key `id`, unique `slug`; no `tenant_id`.
- `public.recipes` is global: primary key `id`, unique `(product_id, version)`; `product_id` references `products(id)`; no `tenant_id`.
- `public.recipe_ingredients` references `recipes(id)` and `inventory_items(id)`; it has no tenant discriminator.
- `public.branches` has primary key `id`, unique `(tenant_id,id)`, and `tenant_id` references `tenants(id)`.
- `public.branch_inventory` has unique `(branch_id,inventory_item_id)`; it references branch and inventory item, but no tenant discriminator.
- The staging schema query returned no rows for `tenant_product_catalog`, `tenant_recipe_scopes`, `recipe_bom_lines`, `branch_product_availability`, or the proposed prep-plan/BOM workflow tables.

### Consequence for tenant catalog and recipe scope

The draft's composite reference to `tenant_product_catalog(tenant_id,product_id)` cannot be promoted until the catalog table exists and its ownership model is proven. Existing global `products` and `recipes` cannot be assigned to tenants by inference. A backfill that maps every product to every tenant would be unsafe. Before creating the official catalog migration, determine an authoritative product-to-tenant assignment source (or define an explicit reviewed onboarding/claim workflow); preserve existing product/recipe IDs and require explicit mapping. Add the required unique keys and composite foreign keys only after that mapping is reviewed.

The recipe scope must prove all three links: tenant catalog membership, `recipes.product_id`, and branch membership. Do not add `tenant_id` to legacy `recipes` or `recipe_ingredients` without an explicit data migration and verified ownership source.

### POS/payment schema baseline

Staging currently has POS sale/tender, payment record, settlement/item, and refund records. Existing payment methods do not include `card` across all relevant constraints. The draft `POS_PAYMENT_METHODS_DRAFT.sql` only expands checks; it is not a provider integration. Provider/terminal configuration, durable payment intents, signed webhook verification, provider event deduplication, gross/fee/net settlement matching, and refund reversal linkage remain required before card can be enabled.

### Exact-head CI evidence

On candidate head `892cb04d5061e498f1bdb35699e068585af454c7`, these PR-associated workflows completed successfully:
- Disposable local Supabase migration replay (run 46185844901).
- Free CRM disposable database replay (run 46185845864).
- Free quality checks (run 46185844907).
- Procurement receiving contract (run 46185844902).
- Procurement requisition contract (run 46185844989).
- Staging runtime CORS probes (run 46185844987).
- Staging Kitchen KDS offline contract (run 46185844898).
- Stock transfer same-tenant boundary (run 46185844903).

These results validate the current repository migration chain and listed contracts only. They do not validate absent Kitchen/Production or Menu/Recipe migrations, authenticated tenant A/B E2E, or any E6 transaction reconciliation.

### Staging Advisor baseline

Read-only Supabase Advisor results report one security warning (`auth_leaked_password_protection`: disabled) and 168 performance findings for unindexed foreign keys. These are staging findings to triage by constraint and workload; do not add indiscriminate indexes. No database mutation was performed during this inspection.



## Explicit tenant product mapping implementation (2026-11-29)

Source-level changes on the PR branch:

- `publishProductCatalog` now requires an existing global `productId`, matching SKU/name, and per-product mapping evidence with source `owner_approved_explicit` plus an evidence reference. It rejects duplicate product IDs, SKUs, branch IDs, missing evidence, and incomplete server mapping results.
- The Menu/Recipe SQL design draft now defines `publish_product_catalog` as a service-role-only RPC. It requires an active tenant-level owner/admin/HQ membership (or active platform owner), validates that the global product ID matches its stored slug/name, requires explicit mapping evidence, validates every branch against the same tenant, and records mapping events in an append-only evidence table. Existing branch availability is not overwritten by catalog republishing.
- Tenant category parent links now use a composite `(tenant_id,parent_id)` FK so a category cannot parent to another tenant's category.
- No automatic product-to-tenant backfill is included. Historical `order_items` and `pos_sale_items` are intentionally not used as catalog ownership evidence.

Read-only staging data sample:
- `products`: 4 rows.
- `branch_product_capacity`: 1 row / 1 distinct product, joined to a branch in tenant `00000000-0000-4000-8000-000000000001`.
- `order_items`: 21 rows / 3 distinct product IDs; historical sales/order lines are not accepted as catalog claim evidence.
- `pos_sale_items`: 6 rows / 1 distinct product ID.
- `recipes`: 1 row / 1 distinct product ID.
- `branch_inventory`: two tenant partitions each have two distinct inventory items. Legacy inventory items are also global, so a tenant-scoped inventory catalog/approval relation is required before BOM lines may reference them.

The mapping module, its tests, and the SQL design draft are source-level implementation only. The RPC is not in an official migration and has not been applied to staging. The SQL draft still requires full disposable database replay and review before promotion.



## Tenant catalog and BOM foundation implementation (2026-11-29)

Additional source-level implementation now on the PR branch:

- The product catalog mapping relation distinguishes `pending_approval` from `approved`. Existing `branch_product_capacity` rows are backfilled only as `pending_approval`, with source/evidence reference `branch_product_capacity:<branch_id>:<service_date>`; they are not activated by discovery.
- `publish_product_catalog` is the explicit tenant-owner approval/publication RPC. It validates tenant-level membership, global product ID/slug/name parity, explicit owner-approved evidence, branch-to-tenant membership, and preserves existing branch availability on conflict. Mapping history is append-only; source-discovery and approval are separate events.
- Legacy `inventory_items` are also global. The draft creates `tenant_inventory_catalog` and backfills only item IDs already connected to a tenant through `branch_inventory` joined to `branches`. It does not assign every global inventory item to every tenant.
- `tenant_recipe_scopes` ties a legacy recipe to its tenant catalog product with composite FKs.
- `recipe_bom_versions` and `recipe_bom_lines` provide tenant-scoped, versioned BOM storage. Lines must reference either an active tenant inventory item or an active tenant child recipe. Composite FKs prevent cross-tenant recipe/inventory references; a partial unique index permits one active BOM version; line rows are immutable to service_role after insert.
- `save_recipe_bom` now checks branch authorization, tenant recipe/catalog scope, optimistic version sequence, stable payload hash/idempotent replay, active child recipe scope, and recursive BOM cycle detection. It records an audit event.

### Important limits

These are still design-draft SQL and source/test changes, not official migrations. They have not been applied to staging. `activate_recipe_version`, price-change request, stock availability quote, recipe-change request/approval/rollout, and full Kitchen/Production integration with the new BOM tables remain unfinished. Kitchen's current draft costing/prep routines still need to consume the tenant BOM model rather than relying on legacy global `recipe_ingredients`.

The exact-head Actions status for commit `5ed902c55c3c9ec0b71c2c5ee96f65fa7fb448ec` is not yet available from the PR-associated workflow query. A prior static-check run on `947304138a4ba7c18cc5ddc20f7c58c1a9c9199c` failed one newly added SQL assertion because its regex expected a single-source mapping constraint; that assertion was corrected in later commits. Do not treat later unexecuted tests as PASS. Vercel continues to report the external `build-rate-limit` failure.



## Superseding current status — exact PR head `b45120f5cffd70a0c70469dc77724d99b4f98594` (2026-11-29)

The historical draft-only status above is superseded for Menu/Recipe and Kitchen/Production by two official, transaction-wrapped migrations:

- `supabase/migrations/20261129050000_menu_recipe_workflows.sql`
- `supabase/migrations/20261129051000_kitchen_production_workflows.sql`

Exact source comparison at this head confirms **9/9 Menu/Recipe** and **9/9 Kitchen/Production** adapter RPC names and parameter names match their SQL declarations. The migrations include tenant/branch composite constraints, forced RLS for newly introduced workflow tables, explicit function ACL revocations and service-role grants, and idempotency constraints. The production output trigger function has no direct PUBLIC/anon/authenticated EXECUTE grant.

Exact-head workflow evidence:

- Disposable local Supabase migration replay: run `46195123248`, job `141134470853`, **success**.
- The replay then executed `supabase test db`: **19 files, 1,678 assertions, zero failures**.
- `menu_recipe_kitchen_rpc_parity.test.sql` passed its 35 structural/ACL/FK assertions.
- Free quality checks: run `46195123254`, job `141134470884`, **success**.
- KDS offline, CORS, procurement requisition/receiving, stock-transfer boundary, and CRM disposable workflows completed successfully at the same head.

These are repository and disposable-database checks, not staging E2E or E6 proof. The pgTAP parity file checks function presence/signatures, RLS, ACL and key composite FKs; it does not yet simulate every KDS, BOM, prep reservation, pricing or rollout transaction.

Read-only staging inspection confirms latest applied migration remains `20261128083515`; the new catalog/BOM/prep tables and RPCs are absent. No staging or production mutation has been performed. The tenant A/B acceptance workflow and KDS/POS/stock positive E2E require manual dispatch on the trusted `staging` branch. The connected GitHub action tools in this session do not expose workflow dispatch, so no authenticated staging run is claimed.

POS payment remains a blocker: all seven payment/provider/settlement/refund adapter RPCs remain unimplemented in official migrations, and the provider-neutral HMAC helper is not wired to a selected provider's documented scheme/credentials. Card remains unavailable. Ticket E6 reconciliation, independent review, and Vercel preview remain open; Vercel reports `build-rate-limit`. PR #164 stays Draft/Open/unmerged; release flags remain closed.


## Current source patch — exact branch head candidate (2026-11-29)

The source branch now contains a Kitchen/Production correction set; the exact latest commit from the sequential GitHub file updates is `ccea8f2cee3ba1eddd09d6b10268d03253702494` (verify branch HEAD before relying on this value).

- `calculate_recipe_yield_cost` now requires `p_effective_date date`; the adapter passes it and the domain service validates a real ISO business date.
- Active root and child BOM versions, UOM conversions, and inventory costs are resolved as of that date, not the runner's `current_date`.
- Costing and prep-plan expansion now reject cycles and nesting deeper than 16 rather than silently omitting deeper components.
- The production-output trigger now requires an active `tenant_recipe_scopes` row matching tenant, recipe and product, in addition to active tenant catalog membership.
- The Kitchen adapter contract now reads the official Menu/Recipe and Kitchen migrations, not the older design drafts.
- The SQL pgTAP parity plan is increased from 35 to 40 assertions for effective-date, depth-limit and tenant recipe-scope guarantees.

This patch is source-only. Exact-head CI/disposable replay and pgTAP must pass before this migration is eligible for staging. No staging migration, Edge Function deploy, production change, merge, or release-flag change is claimed.

## POS provider/card dependency disposition

The seven adapter RPCs still have no matching declaration in the eight PR #164 batch migrations. The existing base schema has `payment_records`, `payment_settlements`, `payment_settlement_items`, `refund_records`, and `pos_sales`; their current relationships are legacy/global rather than a complete tenant-scoped provider lifecycle. The legacy settlement matcher compares payment-record or paid-sale amounts to settlement gross and does not implement provider intent, webhook deduplication, card tender, refund compensation or tenant-scoped provider event lineage. A new migration must not be drafted until its tenant/branch binding and source-payment lifecycle are designed against these exact columns and the relevant current migrations.


## 2026-11-29 — POS payment safety gate

The POS checkout path was inspected end-to-end across the UI, Edge Function and database RPC. The current database checkout RPC creates a paid sale and the legacy tender path could accept bank transfer/QRIS split allocations without a verified provider event. The payment-provider RPC family is not yet deployed. This was a false-paid risk.

An interim fail-closed guard is now applied at all three layers:
- Edge Function `erp-create-pos-sale`: rejects non-cash and any split tender before calling `pos_create_order_with_fulfillment_atomic`.
- Edge Function `erp-sync-offline-operation`: rejects non-cash and split tender before calling the same RPC.
- SQL `pos_create_order_with_fulfillment_atomic`: independently rejects non-cash and split tender, so a direct service-role RPC call cannot bypass the Edge Function.
- POS UI: QRIS, card and bank-transfer options are disabled; split tender is disabled. Cash remains available.

Stable rejection codes:
- `POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED`
- `POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED`

This is a safety gate, **not** a completed card/provider integration. The provider-neutral adapter methods exist, but the official SQL RPCs are still missing:
`pos_create_payment_intent_atomic`, `pos_record_tender_atomic`, `pos_apply_provider_event_atomic`, `pos_reconcile_settlement_atomic`, `pos_request_refund_atomic`, `pos_decide_refund_atomic`, `pos_process_refund_atomic`, `pos_void_sale_atomic`.

The selected provider for POS card/QRIS has not been specified. Do not assume the Xendit payroll payout adapter is also the POS payment gateway. Provider-specific intent creation, callback signature verification, settlement ingestion and refund execution remain blocked on an explicit provider decision. No credentials or provider configuration were added.


## Order Management RPC parity and dependency correction — 2026-11-29

The Order Management adapter and its two SQL design drafts were rechecked against the current branch source.

- Adapter calls: **12**.
- SQL draft declarations: **12**.
- Matching service-role grants: **12/12** exact argument counts.
- The branch-level source contract now checks adapter/RPC parity, RLS-loop dependency ordering, branch-local business-number uniqueness, business-day cutoff presence, and timeline idempotent replay behavior.

Four draft defects were corrected in source:
1. order_business_number_sequences is created before the RLS loop references it.
2. generate_business_order_number and list_order_timeline service-role grants now match their five- and four-argument declarations.
3. Business-number uniqueness uses the existing orders.branch_id key; staging public.orders has no tenant_id, so the draft does not assume one.
4. Timeline retries now return the prior event before optimistic-version rejection; reusing a source-event key for a different order/branch fails with an idempotency-collision error.

The draft adds branches.business_day_cutoff with an 18:00 default to match the currently deployed online-order cutoff. Staging currently has branch timezone but no business_day_cutoff column. The existing checkout function still contains a hard-coded 18:00 cutoff; configurable per-branch cutoff is therefore **not accepted** until the canonical checkout function is updated and tested with the new column.

**Dependency blocker:** pos_actor_can_access_branch(uuid,uuid,uuid) is declared by 20261128103000_pos_shift_cash_workflow.sql in the branch, but is absent from the current staging database. The Order Management SQL remains a design draft, not an official migration. It must be replayed only after the POS shift/cash dependency and all referenced relations are included in the same disposable migration chain. No staging or production migration was applied.

Latest Order Management source/test patch commit: 4f40c244aaa179fbacb7a3b9554de1ca0b762e02. The most recent successful Free quality run is on the preceding exact candidate commit d13b405c3dabd21c2289cfdd6a86acd167583dd3; it is **not** evidence that the subsequent Order Management draft changes passed CI. Await CI on the current PR head.


## 2026-11-29 — Cross-domain RPC signature and Order Management promotion review

The canonical PR153 migrations were inspected at their renamed migration paths. Current Edge Function RPC calls match official declarations:
- CRM 12/12, HR 16/16, Franchise 11/11, Procurement Supplier 3/3, Delivery 5/5, SaaS 6/6, BI 3/3.
- Server adapters: BI 6/6, Delivery 10/10, SaaS 9/9, Branch Operations 11/11.
- A read-only database signature probe covered 148 call occurrences / 130 unique RPC names; 115 existing functions were found with zero required-argument-name mismatches. Fifteen new PR164 Executive/POS functions are not yet in shared staging because their migrations have not been applied.

The PR146 payroll payout adapter is separate and unmerged. It calls six bank-statement/payment-clearing RPC names that are not present in the official HR migration and has no SQL migration of its own. Do not enable real payouts from this adapter.

### T10–T16 Order Management draft is not promotable

The current draft actor signatures for `generate_business_order_number` and `list_order_timeline` now match the adapter. Remaining blockers:
1. `order_business_number_sequences` is in the RLS loop before `CREATE TABLE`.
2. `generate_business_order_number` has five args, while its REVOKE/GRANT signature uses four.
3. `append_order_timeline_event` accepts but does not persist/use the idempotency key and bypasses `pos_transition_order_state_atomic`.
4. `cancel_order_with_compensations` marks a refund requested without inserting a refund record and does not release routing capacity.
5. `reserve_order_branch` selects by order ID without proving the order's existing branch belongs to the supplied tenant; legacy unassigned orders can be claimed across tenants.
6. Quote/routing omit approved tenant catalog and branch availability checks.
7. Postal routing records `staff_assignment` as the selection source.
8. Capacity release has no once-only marker and can decrement slot capacity more than once.
9. Availability quote omits the tenant catalog and branch availability checks.

Do not generate an official migration from these drafts until all nine blockers are fixed and tenant-boundary, idempotency, transition, refund and capacity-compensation tests pass.

### Exact-head CI note

The current PR #164 head at the last audit poll was `d13b405c3dabd21c2289cfdd6a86acd167583dd3`: seven workflows passed, while the disposable migration replay job was cancelled. The cancelled replay was retried but remained cancelled. A fresh exact-head replay is required; no shared staging migration was run.


## Exact-head follow-up — Order RPC and migration dependency — 2026-11-29

The current PR branch was re-read after the latest edits. PR #164 remains Draft/Open/unmerged, base `staging`, with no merge or deployment.

### Source changes on the current branch
- Added an Order RPC parity contract that reads the actual adapter, both SQL drafts, and the prerequisite POS shift migration.
- The contract checks all 12 adapter RPC names have exactly one matching SQL declaration and one service-role EXECUTE grant with the same argument count.
- It checks the Order draft's dependency on `pos_actor_can_access_branch(uuid,uuid,uuid)` is supplied by the earlier POS shift/cash migration and that the helper is not executable by PUBLIC/anon/authenticated.
- Latest commits for this hardening: `6c9db737b561a78e50872cd760f184c95fe85af9` (contract addition) and `f04cfd7dba690f2feec0c92e95be2050a2077ff5` (regex/string correction). Exact-head CI has not yet been observed for these commits.

### Staging dependency inspection (read-only)
- Current staging migration history latest version: `20261128083515`.
- `branches` has the required unique key `(tenant_id,id)`; `orders` has no `tenant_id`, so the draft uses the branch relation for tenant scope.
- Existing staging relations include `orders`, `branches`, `order_status_history`, `order_reservations`, `pos_idempotency_requests`, `pos_shifts`, `pos_sales`, `pos_sale_tenders`, `tenant_memberships`, and `admin_audit_logs`.
- The draft itself defines its 11 new Order/routing relations: operating hours/exceptions, service areas/capacity slots, routing decisions, timeline events, cancellation requests, notification preferences/outbox/attempts, and business-number sequences.
- The function `pos_actor_can_access_branch` is not yet in staging; its definition and service-role-only grants are in the prerequisite branch migration `20261128103000_pos_shift_cash_workflow.sql`.
- Therefore the required disposable replay chain must include the existing staging baseline, POS shift/cash migration, order state transition migration, and both Order SQL design files in dependency order. The Order drafts are not applied to staging and are not yet official migration files.

### Exact-head automation limitation
The repository's `.github/workflows/quality-checks.yml` is configured for branch push, pull request, and manual dispatch. The connected GitHub action surface in this session exposes run/job inspection and rerun operations, but no workflow-dispatch operation. A source commit triggers the push workflow, but a successful result must still be read from the resulting run; no run is presumed.

### POS acceptance boundary
The staging database remains unchanged. The single-cash tender migration is present in the PR branch, but non-cash provider verification, split tender allocation, refund/provider settlement linkage and the complete cash/receipt/stock/KDS/Finance reconciliation remain separate acceptance gates. Historical P01–P09 PASS is not current-head staging acceptance. No E6 claim is made.


## 2026-11-29 — Exact disposable replay result and follow-up Order routing review

### Exact-head disposable replay evidence

- PR #164 head b74f2ee96cdcaf199f8a0bcc471757d13fe21db1 completed both isolated database workflows successfully.
- Main disposable replay: every repository migration applied, including the generated temporary Order Management migration 20261129081358_order_management_workflows.sql; **20 pgTAP files / 1,770 assertions / 0 failures**.
- CRM disposable replay: canonical CRM schema verification found all 17 expected tables; targeted crm_loyalty.test.sql completed **48 assertions / 0 failures**.
- Free quality checks and the KDS offline, procurement receiving/requisition, stock-transfer tenant-boundary, and staging CORS contract workflows all passed on that head.
- The CRM workflow was corrected to run its CRM-specific pgTAP file after canonical migration replay. The complete pgTAP repository suite remains covered by the main disposable replay.
- These results certify only commit b74f2ee96cdcaf199f8a0bcc471757d13fe21db1. Subsequent routing hardening commits 86755483224692af12e21d9f446e7cb03ed4a11d, ef2871ab04699891aec872f1eaf94bc38e1a44f0, 971ece600eebcb206110ad8e97b6600809aeec64, and e75134f60f54326026cc275cde3c8c7dc11ed142 require a new exact-head replay before acceptance.

### Routing and capacity hardening added after that replay

- Availability quote and branch reservation now require an approved, active tenant_product_catalog mapping and an effective branch_product_availability row for the selected branch.
- Postal routing verifies that an existing order branch belongs to the requested tenant and does not reroute an order already assigned to another branch.
- The misleading branch_selection_source='staff_assignment' write was removed from automatic postal routing.
- order_branch_routing_decisions.capacity_released_at and a replay guard were added so a repeated capacity release cannot decrement the branch slot more than once.
- Contract and pgTAP coverage was extended for these safeguards. These new checks have not yet been validated on an exact current-head replay.

### Promotion blockers — do not create/apply a canonical Order migration yet

The latest source review still identifies material workflow issues that a passing schema replay does not prove away:

1. append_order_timeline_event delegates non-reservation status changes to pos_transition_order_state_atomic and uses the canonical state-version guard. Reservation-only events increment the order version without changing a payment/operational/fulfillment status. This source-level parity is present; transactional concurrency and replay behavior still require runtime evidence.
2. Paid cancellation now writes a durable order_refund_requests row bound to the sum and IDs of paid payment_records, and fails closed if the paid source ledger is absent. This records a refund request only; provider submission, settlement, and completion remain unimplemented.
3. Cancellation now invokes release_order_branch_capacity when a routing decision exists, with a once-only capacity_released_at marker; legacy reservations without a routing decision are released directly. Runtime assertions must still prove product and slot counters reconcile exactly once.
4. Cancellation still directly changes orders.operational_status and state_version instead of calling pos_transition_order_state_atomic. This bypass must be resolved without breaking customer tracking-token cancellation (which may not have an authenticated branch actor), and must receive transaction-level tests before promotion.
5. branches.business_day_cutoff is introduced by the draft but the existing checkout path still uses a hard-coded 18:00 cutoff. Configurable per-branch cutoff remains unproven until checkout is wired to the column.
6. The generated Order migration is still ephemeral inside the disposable workflow. No canonical checked-in migration is promoted from the drafts yet.

The source drafts remain design-only. Resolve the cancellation state-machine and business-day-cutoff gaps, add transaction-level tests for transition/refund/capacity compensation and idempotent replay, then check in the canonical migration and replay the full chain again. Do not apply it to staging before those gates pass and the Owner accepts the staging migration window.

### Staging/POS acceptance boundary

The disposable replay does not mutate shared staging. No migration in this chain has been applied to staging during this review, no new POS staging transaction has been created, and no E6 reconciliation has been performed. Staging POS acceptance remains pending for the exact reviewed migration chain and must reconcile sale totals, tender allocations, cash drawer ledger, stock movements, KDS tickets, immutable receipt snapshots, and audit events. Non-cash and split tender remain intentionally fail-closed pending provider verification and settlement integration.


## Atomic POS receipt persistence correction — 2026-11-29

The POS receipt lifecycle was tightened in the current PR source. Previously the Edge Function called `erp_get_pos_receipt` only after `pos_create_order_with_fulfillment_atomic` returned, so the immutable receipt insert was outside the sale/fulfillment transaction. The previously applied `20261129104914_20261128104000_pos_sale_fulfillment_types.sql` migration file was restored byte-for-byte to preserve migration immutability. The replacement function is now in the additive source-only migration `20261129180000_pos_atomic_receipt_persistence.sql` (not applied to shared staging). That function calls `erp_get_pos_receipt(p_branch_id, v_sale_id, p_actor_user_id)` after sale and fulfillment rows/events are persisted but before returning. It validates receipt id, version and snapshot, adds the immutable snapshot to the idempotent response, and includes receipt ID/version in the fulfillment audit event. Any receipt failure raises `POS_RECEIPT_PERSISTENCE_REQUIRED` and rolls back the transaction.

A contract test in `tests/contracts/pos-sale-fulfillment-types.test.mjs` verifies call ordering and fail-closed response fields. The preceding PR #164 head `007ffc7df71f3e209325f72f8d30e48cce87efe2` (before the additive migration was introduced) passed all eight workflow checks: Free quality checks run `46261275892`, disposable local Supabase migration replay run `46261275883`, CRM disposable database replay run `46261275874`, procurement requisition/receiving contracts, stock-transfer same-tenant boundary, KDS offline contract and staging runtime CORS probes. The additive migration was added in commit `762b8d1724ef97d91eccc7a093cb642cc00ed8a6`; the contract-test regex correction followed in `b1eec7776ed0a00561769a1f1f4a6083bb1516d7`. PR #164 exact head `ecb53604b879ed28dc70ec4c121487eaf126f0ab` now passes all nine workflow runs. The additive receipt migration and corrected contract test are included in the tested source tree. Free quality checks run `46262006023` PASS; disposable local Supabase migration replay run `46262006088` PASS; CRM disposable database replay run `46262006056` PASS; procurement requisition run `46262006064` PASS; procurement receiving run `46262005984` PASS; stock-transfer same-tenant boundary run `46262006008` PASS; KDS offline contract run `46262006038` PASS; staging CORS probes run `46262006005` PASS. These are disposable/CI and CORS evidence only, not authenticated shared-staging POS transaction E2E or E6. This is not authenticated shared-staging POS E2E or E6. The shared staging database remains unchanged, and no E6 transaction has been run.

 
## Live staging delta — 2026-11-30

The prior staging inventory has advanced from 109 to **111 applied migration-history entries**. The two additive entries are `crm_customer_segmentation_atomic` (CRM D10-F03) and `pos_midtrans_snap_v4_redirect_allowlist` (Midtrans Snap v4 redirect persistence). Their source migration files are in the repository and were replayed in disposable Supabase CI before staging application.

CRM segmentation was tested against the actual staging Postgres database using isolated transaction fixtures. Forced RLS, tenant/branch composite scope, service-role-only RPC execution, idempotent snapshot creation, actor denial, snapshot membership and the audit event were asserted; the transaction was rolled back. This proves the CRM database workflow, not the authenticated CRM UI or complete POS/Finance/consent reconciliation.

The Snap v4 migration updates `pos_attach_midtrans_snap_atomic` to accept only the exact sandbox host with the v2 legacy path or v4 redirection path. The authenticated E6 rerun after application is still required; no Midtrans E6 status is promoted until a real sandbox Snap, signed webhook event, settlement match and Finance ledger reconciliation are persisted and verified.

## Superseding live-staging and adapter parity audit — 2026-12-01

This section supersedes earlier historical statements in this document that Menu/Recipe RPCs or POS provider/payment RPCs were absent from staging. Those earlier statements described a prior schema snapshot.

### Migration ledger and source manifest

- Staging migration history contains **111 applied entries**, latest version `20261129191152` (`pos_midtrans_snap_v4_redirect_allowlist`).
- All 111 corresponding `supabase/migrations/{version}_{name}.sql` source paths were fetched successfully from the audited PR #164 branch.
- The per-version inventory is committed in `docs/MIGRATION_MANIFEST_STAGING_2026-12-01.md`.
- Important limitation: Supabase migration history records version/name, not the original SQL blob hash. Source-path presence therefore does **not** prove that the bytes currently in Git equal the bytes originally applied to staging. The manifest deliberately marks that as a separate verification gate.
- No staging migration, backup operation, preflight mutation, or production mutation was performed.

### Live staging catalog probes

Read-only SQL against project `higoadrzxnhzbbwhdbmh` confirmed:

- **Menu/Recipe:** all 11 catalog/recipe workflow and tenant-mapping functions are present: `map_tenant_inventory_item`, `map_tenant_recipe_scope`, `publish_product_catalog`, `set_branch_product_availability`, `resolve_effective_product_price`, `request_product_price_change`, `save_recipe_bom`, `activate_recipe_version`, `quote_menu_stock_availability`, `request_recipe_change`, and `approve_and_rollout_recipe_change`.
- **POS payment/refund:** all 8 adapter RPCs are present: `pos_create_payment_intent_atomic`, `pos_record_tender_atomic`, `pos_apply_provider_event_atomic`, `pos_reconcile_settlement_atomic`, `pos_request_refund_atomic`, `pos_decide_refund_atomic`, `pos_process_refund_atomic`, and `pos_void_sale_atomic`. The inspected functions are restricted to `service_role`; privileged functions use a pinned empty search path.
- **Executive approval:** staging contains `executive_approval_requests`, `executive_approval_policies`, `executive_approval_delegations`, and `executive_approval_decisions`, with the canonical `list_pending_approvals`, `claim_approval`, `decide_approval`, decision-history and delegation RPCs.

### PR #164 POS payment adapter corrections

The live SQL signatures exposed source parity defects that were corrected in PR #164:

1. `pos_record_tender_atomic` requires explicit manual-approval arguments. The adapter now sends `p_manual_approval_id` and `p_manual_approved_by`; provider-event IDs are no longer misrouted through the manual-tender RPC. The domain requires independent approval for manual QRIS/bank-transfer tenders and rejects card/provider tenders through this RPC.
2. `pos_apply_provider_event_atomic` requires provider order ID, provider transaction ID, transaction status, status code and fraud status in addition to sale/amount/signature evidence. The adapter now maps all required fields and serializes the timestamp as text. The domain accepts the durable `recorded` result for non-final provider statuses as well as `applied` and `duplicate`.
3. `pos_reconcile_settlement_atomic` requires explicit source allocation items; the adapter and domain now pass and validate them.
4. Refund creation now calls the POS-specific `pos_request_refund_atomic`, passes sale-item allocations and requires the returned unified Executive approval ID/version. It no longer calls the legacy generic `erp_create_refund_request_atomic` path.

The updated POS adapter, Midtrans contract and refund approval tests passed on code head `052d5281b2166b1bb925dedb89bc8d661113c5cb`. The subsequent manifest and crosswalk documentation commits require their own exact-head CI result; do not transfer the earlier PASS to a later head.

### Integration conflict disposition

- **#143:** its `20261124134101_pos_checkout_lifecycle.sql` has the same migration version as the applied staging entry but a different Git blob from the canonical source file `20261124134101_20261124193500_pos_checkout_lifecycle.sql`. Do not merge the alternate file: duplicate version and different SQL bytes. The separate FK-index migration is byte-identical to the canonical file.
- **#161:** its split-tender UI/Edge route is based on the older checkout RPC. Do not copy it wholesale into #164's atomic order/fulfillment/KDS/receipt path. The current checkout remains fail-closed for split/non-cash until provider event verification and tender allocation are wired into the canonical transaction.
- **#162:** its approval-center and sales-monitor work is an earlier domain-contract increment. #164 has the persisted approval center and its canonical staging RPC model; carry forward only any demonstrably missing code, not a second persistence layer.
- **#163:** its migration creates alternate `executive_approval_items` and `executive_approval_claim_events` structures and `executive_*` claim/enqueue/decision RPC names. Those tables are absent from staging; the #164 approval request/policy/delegation/decision model is present. Do not integrate #163 in parallel.

### CORS staging blocker

The latest staging Vercel deployment is READY at commit `a95dc275a3ca17a20b2cf155f868c345461a16b5`; its stable branch alias is `https://dlice-landing-page-git-staging-dlice8888-7332.vercel.app`. This deployment is **not** the exact PR #164 head.

The runtime CORS probe against `dlice-orders` returned:

- registered staging alias: HTTP 403, no `Access-Control-Allow-Origin`;
- foreign origin: HTTP 403, no `Access-Control-Allow-Origin`;
- request without `Origin`: HTTP 200, no fallback `Access-Control-Allow-Origin`.

The function reads the exact-origin allowlist exclusively from `DLICE_ALLOWED_ORIGINS`; there is intentionally no source-code fallback. The registered Vercel staging alias is therefore absent from, or not correctly delimited in, that Supabase Edge Function secret. Add the exact origin above to the existing comma-separated `DLICE_ALLOWED_ORIGINS` value in the **staging** Supabase project, preserving all existing origins, then rerun the CORS probes and login. No secret was changed in this session because the connected Supabase actions do not expose secret mutation.

### Acceptance boundary

- Split tender remains intentionally fail-closed; the UI and Edge route must not mark non-cash allocations paid without verified provider events.
- POS hold/resume, payment/order/fulfillment state separation, receipt and KDS source paths are not E6 evidence. Authenticated staging POS E2E and full reconciliation of sale, tender, drawer, stock, KDS, immutable receipt, Finance and audit records remain open.
- Exact-head main disposable migration replay must finish PASS after the latest commits. CRM disposable replay, quality and other contracts are tracked separately.
- PR #164 remains open/unmerged. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`; production remains audit-only.
