# Six-domain extraction manifest and 12-owner exact-head reconciliation
Date: 2026-12-14
Source PRs inspected: #290 (`refactor/canonical-reusable-contract-jobs`), #164 (`feat/executive-pos-order-workflows-20261128`), #162 (`feat/executive-pos-workflows-20261128`).
Canonical destination: Quality / Compliance / Security PR #289, branch `reconcile/canonical-18-domains-20261212`.
Scope: read-only extraction planning and GitHub metadata/check inspection. No merge, no Production mutation, no Staging business-data mutation, and no six new PRs created.

## 1. Source inventory and extraction rules

| Source PR | Head | Changed paths | Purpose / caution |
|---|---|---:|---|
| #290 | `6ede67f7ccd129a09f07dad64d7a83e939c1824a` | 767 | Broad umbrella; contains reusable workflow changes, audit/docs, domain code, migration archives, migrations and tests. Must not be copied wholesale. |
| #164 | `80080ea7c21dca746915d4d2d3a6dfe08b44fffb` | 210 | Executive/POS/Order/Kitchen/Menu/Inventory implementation; overlaps Kitchen, Delivery, CRM, POS and shared runtime. |
| #162 | `7413af0a9aa5dfce22103e4e209fffe61a2f8543` | 68 | Executive/POS foundations and shared domain services; overlaps #164 and must be treated as ancestor/related work, not a separate domain. |

Extraction rules:
1. Each owner PR must be based on the intended integration target and contain only its domain's unique implementation plus necessary shared changes explicitly justified in its PR body.
2. Do not duplicate a migration under both `supabase/migrations` and `docs/migration-source-archive`; archive files are provenance evidence, not executable migration sources.
3. Preserve exact source blob hashes and migration timestamps. Do not rename or re-timestamp an already-applied migration.
4. Each migration must have a paired pgTAP/security test and a contract/runtime test where applicable.
5. Shared files (notably `erp.html`, `supabase/functions/dlice-orders/index.ts`, order/fulfillment state, workflow YAML, and shared adapters) require explicit ownership/merge-order notes. Never allow two domain PRs to independently replace the same shared file without rebasing and re-running checks.
6. A green check on an ancestor or source PR is not proof for a new extracted branch. Re-run the required checks on the final exact head.

## 2. Domain manifests

### 2.1 Kitchen & Production

**Candidate paths**
- Workflow: `.github/workflows/staging-kds-pos-stock-positive-e2e.yml`, `.github/workflows/staging-kitchen-kds-contract.yml`.
- Documentation/specification: `docs/ORDER_FULFILLMENT_PRODUCTION_FINANCE_ROLLOUT.md`, `docs/POS_TENANT_RECIPE_BOM_ROLLOUT.md`, `docs/implementation/KITCHEN_ROUTING_FOOD_SAFETY_ALLERGENS_2026-11-27.md`, `docs/implementation/MENU_RECIPE_BOM_UNIT_ECONOMICS_2026-11-27.md`, `docs/release/2026-12-07-production-floor-finished-goods.md`, `docs/release/production-readiness-assessment.md`.
- SQL draft/provenance: `docs/implementation/sql/KITCHEN_PREP_MODE_DRAFT.sql`, `docs/implementation/sql/KITCHEN_PRODUCTION_WORKFLOWS_DRAFT.sql`, `docs/implementation/sql/MENU_RECIPE_WORKFLOWS_DRAFT.sql`, `docs/migration-source-archive/20261208/20261129050000_menu_recipe_workflows.sql`, `docs/migration-source-archive/20261208/20261129051000_kitchen_production_workflows.sql`, `docs/migration-source-archive/20261208/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql`, `docs/migration-source-archive/20261208/20261130102500_kds_ticket_item_tenant_scope.sql`, `docs/migration-source-archive/20261208/20261203130000_pos_sale_tenant_recipe_bom_consumption.sql`.
- Application code: `src/kds-lifecycle.mjs`, `src/kds-prep-sla.mjs`, `src/kds-station-board.mjs`, `src/kitchen-routing-food-safety-allergens.mjs`, `src/production-consumption-reconciliation.mjs`, `src/production-mode-router.mjs`, `src/production-prep-planner.mjs`, `src/recipe-bom-editor.mjs`, `src/recipe-bom-unit-economics.mjs`, `src/recipe-change-workflow.mjs`, `src/recipe-version-lifecycle.mjs`, `src/recipe-yield-costing.mjs`, `src/supabase-kitchen-production-adapter.mjs`, `src/supabase-menu-recipe-adapter.mjs`.
- Migration candidates: `supabase/migrations/20261129104916_20261129050000_menu_recipe_workflows.sql`, `supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql`, `supabase/migrations/20261129151410_pos_payment_success_dispatch_kds.sql`, `supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql`, `supabase/migrations/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql`, `supabase/migrations/20261203140622_pos_sale_tenant_recipe_bom_consumption.sql`, `supabase/migrations/20261207124419_production_floor_finished_goods_separation.sql`.
- SQL tests: `supabase/tests/menu_recipe_kitchen_rpc_parity.test.sql`, `supabase/tests/pos_sale_tenant_recipe_bom.test.sql`, `supabase/tests/production_recipe_direct_access_acl.test.sql`.
- Contract tests: `tests/contracts/kds-lifecycle.test.mjs`, `tests/contracts/kds-prep-sla.test.mjs`, `tests/contracts/kds-station-board.test.mjs`, `tests/contracts/kitchen-kds-offline-contract.test.mjs`, `tests/contracts/kitchen-production-workflows.test.mjs`, `tests/contracts/kitchen-routing-food-safety-allergens.test.mjs`, `tests/contracts/menu-recipe-engineering-workflows.test.mjs`, `tests/contracts/production-consumption-reconciliation.test.mjs`, `tests/contracts/production-mode-router.test.mjs`, `tests/contracts/production-prep-planner.test.mjs`, `tests/contracts/recipe-bom-editor.test.mjs`, `tests/contracts/recipe-bom-unit-economics.test.mjs`, `tests/contracts/recipe-change-workflow.test.mjs`, `tests/contracts/recipe-version-lifecycle.test.mjs`, `tests/contracts/recipe-yield-costing.test.mjs`, `tests/contracts/supabase-kitchen-production-adapter.test.mjs`, `tests/contracts/supabase-menu-recipe-adapter.test.mjs`, `tests/contracts/tenant-recipe-bom-edge.test.mjs`.
- Staging test: `tests/staging/kds-pos-stock-positive.mjs`.

**Dependency edges**
- Menu & Recipe catalog/scope and active BOM versions precede production prep and batch execution.
- POS shift/branch authorization is a direct prerequisite: the kitchen migration header explicitly depends on `pos_actor_can_access_branch()` from the POS shift foundation.
- Inventory raw-material ledger and approved UOM conversions precede production consumption; production batch completion creates Finished Goods; POS sale consumes Finished Goods only.
- POS payment success dispatches KDS, so POS payment/fulfillment events are an upstream dependency.
- Kitchen must not expose BOM to cashier/reseller/ordinary branch roles; retain server-only recipe access ACL tests.

**Migration/provenance warning**
- The kitchen workflow migration references POS shift foundation and tenant catalog tables.
- The two KDS tenant-scope timestamps in the source inventory are duplicate/renamed candidates; compare their contents and applied migration provenance before retaining either executable source.
- #290's migration archive is not itself an executable migration source. Verify the canonical `supabase/migrations` source against #164 and the applied staging history before extraction.

### 2.2 Branch Operations

**Candidate paths**
- Workflow: `.github/workflows/150-branch-concurrency.yml`, `.github/workflows/branch-operations-disposable-replay.yml`.
- Documentation: `docs/BRANCH_OPERATIONS_CHECKLIST_ROLLOUT.md`, `docs/POS_ERP_MULTI_BRANCH_OPERATING_MODEL.md`, `docs/implementation/150_BRANCH_CONCURRENCY_DRILL.md`, `docs/implementation/BRANCH_OPERATIONS_EVIDENCE_WORKFLOWS_2026-11-27.md`, `docs/implementation/BRANCH_OPERATIONS_SCHEMA_READINESS_GATE_2026-11-28.md`, `docs/implementation/sql/BRANCH_OPERATIONS_CONCRETE_PERSISTENCE_DRAFT.sql`, `docs/security/BRANCH_WORKER_PROFILE_ROLE.md`.
- Script: `scripts/prepare-branch-operations-migration.sh`, `scripts/qa/150-branch-concurrency.sh`.
- Application: `src/branch-operations-costing-integration.mjs`, `src/branch-operations-supabase-repository.mjs`, `src/branch-operations-ui.mjs`, `src/branch-operations-workflows.mjs`.
- Edge Function: `supabase/functions/_shared/branch-operations-repository.ts`, `supabase/functions/branch-operations/index.ts`.
- Migration/foundation candidates: `supabase/migrations/20261020193327_multi_branch_pos_erp_foundation.sql`, `supabase/migrations/20261124121032_atomic_branch_checklist_audit.sql`, `supabase/migrations/20261124121124_atomic_branch_assignment_audit.sql`, `supabase/migrations/20261128030033_20261128024514_branch_operations_persistence.sql`.
- SQL tests: `supabase/tests/branch_assignment_atomic_audit.test.sql`, `supabase/tests/branch_checklist_atomic_audit.test.sql`, `supabase/tests/branch_operations.test.sql`.
- Contract tests: `tests/contracts/branch-operations-costing-integration.test.mjs`, `tests/contracts/branch-operations-persistence-sql-contract.test.mjs`, `tests/contracts/branch-operations-rpc-signature-contract.test.mjs`, `tests/contracts/branch-operations-supabase-repository.test.mjs`, `tests/contracts/branch-operations-workflows.test.mjs`.

**Dependency edges**
- Multi-branch tenant foundation and branch/tenant composite keys precede all branch operations persistence.
- HR membership, job position and branch assignment permissions precede task assignment/approval actions.
- Storage private-bucket authorization and audit log schema precede evidence and compliance workflows.
- POS branch activity/shift and Finance cost attribution are downstream consumers; keep them as integration edges, not duplicated implementation.

**Blocking status**
- `20261128030033_20261128024514_branch_operations_persistence.sql` is explicitly a DRAFT located under `supabase/migrations`; its header says to generate the official migration after review and that it is not applied to Staging or Production. It is not an approved executable migration source.
- Before a Branch Operations owner PR can be merge-ready: generate a new official migration from the reviewed draft, add RLS/ACL/Storage policy pgTAP coverage, verify branch assignment authorization, and run disposable replay plus 150-branch concurrency checks. Do not manually edit migration history.

### 2.3 Delivery & Fulfillment

**Candidate paths**
- Documentation: `docs/FNB_OS_PHASED_DELIVERY_PLAN.md`, `docs/ORDER_FULFILLMENT_PRODUCTION_FINANCE_ROLLOUT.md`, `docs/implementation/DELIVERY_ATOMIC_WORKFLOW_2026-11-26.md`, `docs/implementation/sql/DELIVERY_ATOMIC_ADAPTERS_EXTENSION_DRAFT.sql`, `docs/implementation/sql/DELIVERY_FULFILLMENT_SCHEMA_DRAFT.sql`, `docs/implementation/sql/DELIVERY_PROVIDER_STORAGE_SCHEMA_DRAFT.sql`, `docs/migration-source-archive/20261208/20261128104000_pos_sale_fulfillment_types.sql`, `docs/release/2026-12-09-delivery-proof-migration-source-reconciliation.md`, `docs/release/2026-12-09-delivery-proof-private-bucket.md`, `docs/release/POS_FULFILLMENT_E6_ACCEPTANCE_2026-12-06.md`.
- Application: `src/delivery-cost-reconciliation.mjs`, `src/delivery-financial-reconciliation.mjs`, `src/delivery-fulfillment-reconciliation.mjs`, `src/delivery-webhook-verification.mjs`, `src/supabase-delivery-adapter.mjs`, `src/workers/delivery-outbox-worker.mjs`.
- Shared upstream code (must be coordinated, not independently owned): `src/order-notification-dispatcher.mjs`, `src/order-payment-fulfillment-state.mjs`, `src/crm-campaign-delivery.mjs`.
- Migration candidates: `supabase/migrations/20261020194817_order_fulfillment_production_finance_controls.sql`, `supabase/migrations/20261023180455_kds_pos_deferred_dispatch.sql`, `supabase/migrations/20261128030020_20261126192501_delivery_fulfillment_provider.sql`, `supabase/migrations/20261129104914_20261128104000_pos_sale_fulfillment_types.sql`, `supabase/migrations/20261129151410_pos_payment_success_dispatch_kds.sql`, `supabase/migrations/20261206070601_pos_sale_fulfillment_transition_atomic.sql`, `supabase/migrations/20261209182140_delivery_proof_private_bucket.sql`.
- SQL tests: `supabase/tests/delivery_proof_private_bucket.test.sql`, `supabase/tests/pos_sale_fulfillment_transition.test.sql`.
- Contract tests: `tests/contracts/delivery-atomic-adapter-worker.test.mjs`, `tests/contracts/delivery-fulfillment-reconciliation.test.mjs`, `tests/contracts/delivery-proof-private-access-contract.test.mjs`, `tests/contracts/delivery-proof-storage-bucket-contract.test.mjs`, `tests/contracts/delivery-sql-contract.test.mjs`, `tests/contracts/order-notification-dispatcher.test.mjs`, `tests/contracts/order-payment-fulfillment-state.test.mjs`, `tests/contracts/pos-sale-fulfillment-transition.test.mjs`, `tests/contracts/pos-sale-fulfillment-types.test.mjs`.

**Dependency edges**
- Order Management's order identity and branch routing precede dispatch creation.
- POS/Order fulfillment state machine precedes delivery state transitions; order, payment and fulfillment statuses remain separate.
- Delivery proof private bucket and branch-authorized Edge Function upload precede proof-of-delivery acceptance.
- Finance settlement/fee reconciliation consumes verified delivery and payment evidence; do not mark fulfilled from a provider callback without signature/idempotency validation.

### 2.4 CRM & Loyalty

**Candidate paths**
- Workflow: `.github/workflows/crm-disposable-db.yml` (shared QA workflow; preserve only once under Quality owner if reusable).
- Documentation: `docs/implementation/CRM_LOYALTY_POS_ORDER_REFUND_SETTLEMENT_FINANCE_2026-11-28.md`, `docs/implementation/CRM_REFERRAL_SUPPORT_LTV_2026-11-27.md`, `docs/implementation/sql/CRM_FINANCIAL_CLOSE_REVIEW_EXTENSION_DRAFT.sql`, `docs/implementation/sql/CRM_LOYALTY_ADAPTERS_EXTENSION_DRAFT.sql`, `docs/implementation/sql/CRM_LOYALTY_EXPIRY_EXTENSION_DRAFT.sql`, `docs/implementation/sql/CRM_LOYALTY_PGTAP_DRAFT.sql`, `docs/implementation/sql/CRM_LOYALTY_SCHEMA_DRAFT.sql`, `docs/migration-source-archive/20261208/20261130120000_crm_customer_segmentation_atomic.sql`, `docs/release/2026-11-30-crm-customer-segmentation.md`.
- Application: `src/crm-customer-ltv-projection.mjs`, `src/crm-customer-segmentation.mjs`, `src/crm-eligible-net-sales.mjs`, `src/crm-financial-close.mjs`, `src/crm-loyalty-domain.mjs`, `src/crm-referral-support-ltv-workflows.mjs`, `src/supabase-crm-segmentation-adapter.mjs`.
- Shared/cross-domain: `src/crm-campaign-delivery.mjs` (CRM campaign orchestration calls Delivery; keep interface boundary explicit).
- Migration candidates: `supabase/migrations/20261128025950_20261126192455_crm_loyalty_financial_close.sql`, `supabase/migrations/20261129190914_crm_customer_segmentation_atomic.sql`.
- SQL tests: `supabase/tests/crm_customer_segmentation.test.sql`, `supabase/tests/crm_loyalty.test.sql`.
- Contract tests: `tests/contracts/crm-customer-ltv-projection.test.mjs`, `tests/contracts/crm-customer-segmentation.test.mjs`, `tests/contracts/crm-loyalty-domain.test.mjs`, `tests/contracts/crm-loyalty-expiry-sql-contract.test.mjs`, `tests/contracts/crm-loyalty-expiry-ui-contract.test.mjs`, `tests/contracts/crm-pos-refund-settlement-finance-integration.test.mjs`, `tests/contracts/crm-referral-support-ltv-workflows.test.mjs`.

**Dependency edges**
- Customer identity/consent and tenant/branch membership are prerequisites for segmentation and loyalty mutations.
- Order, verified payment, refund and Finance settlement are authoritative sources for eligible net sales, points, LTV and financial-close attribution.
- Delivery is a downstream campaign channel; CRM must not take ownership of Delivery dispatch/provider state.
- Retain conservative consent and tenant-isolated customer data handling.

### 2.5 Franchise & Expansion

**Candidate paths**
- SQL draft: `docs/implementation/sql/FRANCHISE_EXPANSION_SCHEMA_DRAFT.sql`.
- Application: `src/franchise-contract-lifecycle.mjs`, `src/franchise-opening-gates.mjs`, `src/franchise-opening-governance.mjs`, `src/franchise-royalty-calculation.mjs`, `src/franchise-royalty-payment-reconciliation.mjs`.
- Migration: `supabase/migrations/20261128030021_20261126192504_franchise_expansion.sql`.
- Contract tests: `tests/contracts/franchise-expansion-contract.test.mjs`, `tests/contracts/franchise-opening-gates-contract.test.mjs`.

**Dependency edges**
- Franchise application/approval and opening gates precede tenant/branch provisioning.
- Tenant bootstrap, access-control and branch readiness gates precede operational activation.
- Finance ledger and approved revenue basis precede royalty accrual/payment reconciliation.
- BI consumes franchise/branch KPIs after authoritative operational and Finance records exist.

### 2.6 BI & Analytics

**Candidate paths**
- Documentation: `docs/implementation/BI_EVIDENCE_INGESTION_2026-11-26.md`, `docs/implementation/BI_FORECAST_REPORT_ALERT_WORKFLOWS_2026-11-27.md`, `docs/implementation/sql/BI_ANALYTICS_SCHEMA_DRAFT.sql`.
- Application: `src/bi-branch-performance.mjs`, `src/bi-forecast-report-alert-workflows.mjs`, `src/bi-lineage-freshness.mjs`, `src/bi-publication-readiness.mjs`, `src/supabase-bi-analytics-adapter.mjs`, `src/workers/bi-evidence-ingestion-worker.mjs`.
- Migration: `supabase/migrations/20261128030026_20261126192509_bi_analytics.sql`.
- Contract tests: `tests/contracts/bi-evidence-ingestion-contract.test.mjs`, `tests/contracts/bi-forecast-report-alert-workflows.test.mjs`.
- Analytics/funnel shared asset: `assets/js/funnel-analytics.js` (verify whether this is public-web analytics or BI product functionality before assigning; do not automatically copy it).

**Dependency edges**
- BI is downstream of Order/POS, Inventory, Procurement, Production, Delivery, CRM, Finance, HR and Branch Operations facts.
- Each metric must retain source entity, formula version, effective time, tenant/branch scope, lineage and freshness evidence.
- Executive Command Center consumes BI read models; BI must not independently mutate source ledgers or become an alternative Finance book.
- Require tenant-scoped read policies and publication-readiness tests before exposing cross-branch/tenant aggregates.

## 3. Shared path ownership and merge order

| Shared path / concern | Required owner coordination |
|---|---|
| `supabase/functions/dlice-orders/index.ts` | Order Management is primary owner; Delivery/CRM/Inventory integrations must be small, separately reviewable adapters/actions. |
| `src/order-payment-fulfillment-state.mjs` and `src/order-notification-dispatcher.mjs` | Order Management owns state semantics; Delivery consumes verified transitions; Kitchen consumes production/KDS dispatch events. |
| `erp.html` | UI integration owner must serialize edits; avoid parallel full-file rewrites from #164/#162 and domain PRs. |
| `crm-disposable-db.yml`, `disposable-migration-replay.yml`, other reusable workflows | Quality owner (#289) is canonical; domain PRs may add callers/fixtures but must not fork reusable implementations. |
| `supabase/migrations/*` | Preserve migration timestamp/name and applied-source provenance; deduplicate same semantic migrations before extraction. |
| Storage buckets / audit logs / role guards | Admin & Access Control and Quality review required before domain-owned data-plane policies are accepted. |

Recommended dependency sequence for six extracted owner PRs:
1. Kitchen & Production foundation after Menu/Recipe + POS shift/branch authorization.
2. Branch Operations persistence after tenant/branch and HR role/assignment prerequisites; blocked until draft becomes reviewed official migration.
3. Delivery & Fulfillment after Order/POS fulfillment state foundation and private proof access.
4. CRM & Loyalty after customer consent, order/payment/refund and Finance source events.
5. Franchise & Expansion after tenant bootstrap, branch readiness and Finance ledger interfaces.
6. BI & Analytics last, after stable source entities and tenant-scoped read models are available.

This is a dependency order, not permission to merge. Each PR remains subject to exact-head checks, review and dependency reconciliation.

## 4. Twelve owner PRs: exact-head, ancestry and check disposition

The comparison below uses each PR's recorded base SHA and current head SHA at inspection time. `ahead/behind` is GitHub compare metadata, not merge approval.

| PR / owner | Exact head | Base | Ahead / behind | Exact-head check disposition | Current blocker |
|---|---|---|---:|---|---|
| #167 Executive Command Center | `d4fb2381644b53cabc59b86f9a5dee0d3e42f1e1` | main | 9 / 0 | workflow validation checks success; staging E6 and apply-migrations jobs were **skipped** | Not E6 evidence; PR is Draft. |
| #181 POS & Checkout | `29807a503aa8606e81342de96a16b6a0ff2097a8` | staging | 159 / 0 | replay/security, migration replay, payment contracts and boundary checks success; one static-checks run was **cancelled** | Mergeability false; shared Edge Function/migrations overlap; rerun complete required checks after reconciliation. |
| #284 Order Management | `8da245f983073c668f67556151575fa0a0620414` | staging | 14 / 0 | latest migration replay and CRM replay success; one earlier migration-replay attempt failed; remaining listed checks success | Resolve old failed attempt context and re-run exact-head suite if required; shared Edge Function overlap. |
| #286 Menu & Recipe | `41f228bd21786aa91b6b86ba289c69c0104fc501` | staging | 12 / 0 | static checks and feature/Midtrans contracts success | No migration replay job observed on this head; confirm menu migration dependency and required suite. |
| #287 Inventory & Warehouse | `bc8d3c84314c74078ca344d1fb4709e82636a0b7` | staging | 6 / 0 | migration replay, CRM replay, quality, boundary, CORS and contracts success | Shared `dlice-orders` integration must be reconciled with #284/#279. |
| #279 Procurement & Supplier | `3ebd2c1afadb255a02f813b611a8defbc08d80b4` | staging | 75 / 0 | migration replay, CRM replay, quality, boundary, CORS, mutation-policy and domain contracts success | Mergeability false; shared Edge Function and Finance/AP ownership overlaps. |
| #216 Finance & Accounting | `56893043df4fdf5dcaa625de56bd387c957c0324` | staging | 59 / 0 | migration replay, CRM replay, quality and feature contracts success | Historical-cash gate overlaps with newer #279 migration/source; review migration identity and supersession before integration. |
| #238 HR & Workforce | `9c2017b0332c23467b5d79408eba6f36e90e7076` | main | 1 / 0 | no check-runs found on exact head | Exposes workflow only; protected staging HR E2E still needs execution on current head. |
| #285 Admin & Access Control | `dbcc7c13218224eafcc970366695bd22e01bd83a` | staging | 13 / 0 | migration replay, replay/security and static checks success | Mergeability false; overlapping workflow files with #289/#291; independent review still needed. |
| #291 SaaS Tenant Management | `91522dfae8569d8c3b3f72bda76bffa22c63392d` | staging | 35 / 0 | migration replay, replay/security and static checks success | Mergeability false; shared security migrations/workflows overlap #285/#289; PR title currently Admin & Access / canonical naming, so clarify owner scope. |
| #107 Integrations & Automation | `db6c5fe2ab7d4539b9e119b172e2f309aec4303e` | staging | 11 / 10 (diverged) | only older checks from 2026-11-19; not current exact-head evidence | Rebase/refresh against current staging and rerun all required checks before accepting as owner PR. |
| #289 Quality / Compliance / Security | `d9ca04da725524d83864606598529eee11bf2fac` | staging | 82 / 0 | exact-head quality checks PASS (push run 49287837560); static-checks and Vercel success; no exact-head migration replay or CRM replay run found | Draft/non-mergeable; run replay and CRM disposable replay on this exact SHA; complete independent review. |

### Check evidence notes
- #167 run IDs 46230552886 and 46230552905 completed with staging jobs skipped; only harness/workflow validation passed.
- #181 run 46458097356 contains a cancelled static-checks job; successful replay and contract jobs do not erase this cancelled required check.
- #284 latest successful migration replay run 48953131907 and CRM replay run 48953131906; older migration replay run 48953128338 failed.
- #287 replay/security run 48955106816 and migration replay run 48955106814 passed.
- #279 replay/security run 48951884202 and migration replay run 48951884213 passed.
- #216 replay/security run 47526373027 and migration replay run 47526372952 passed on that older exact head.
- #285 replay/security run 49282672949 and migration replay run 49282673001 passed.
- #291 replay/security run 49282716355 and migration replay run 49282716290 passed.
- #289 prior-head quality run 49285846574 passed on `8db7d700a4536a951d689708878d510b468404b5`; current-head quality/static run 49287837560 passed on `d9ca04da725524d83864606598529eee11bf2fac`; no current-head migration replay or CRM replay run is associated.

## 5. Required next actions (no merge authorized)

1. Resolve #107 divergence and refresh its base before any owner acceptance.
2. Reconcile shared `dlice-orders`, `erp.html`, workflow YAML and migration-source overlaps among #181/#279/#284/#287/#285/#291/#289.
3. Re-run #181's cancelled static checks and confirm all required checks; do not use #167's skipped staging jobs as acceptance.
4. Confirm #284's earlier failed replay is superseded by the later successful replay on the same SHA; preserve both records.
5. Execute protected HR staging E2E for #238; no check run currently proves it.
6. Execute migration replay and CRM disposable replay on #289 exact SHA `8db7d700a4536a951d689708878d510b468404b5`.
7. Generate/review Branch Operations official migration; do not treat its draft as deployable.
8. Create six domain PRs only after each path manifest is reduced to unique owner paths, shared-path coordination is resolved, and the PR has non-empty domain changes with tests.
9. Keep tenant-isolation/public-routing gates false until P01–P09 all pass; E6 additionally requires authenticated browser E2E plus database reconciliation.
10. No Production writes, no merge, no force-push, no manual `schema_migrations` edits, and no invented Owner price/catalog data.
