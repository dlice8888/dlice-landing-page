# 18-domain file, migration, test and dependency crosswalk — 2026-12-28

Repository: `dlice8888/dlice-landing-page`
Current Staging baseline for this crosswalk: `58b3dfdfcc5849062b80d5036cdc9350a9cf26dd`
Canonical Staging Supabase project: `higoadrzxnhzbbwhdbmh`
Production: untouched.

This is the current owner map after the 45-source-PR extraction and omnibus #481/#482 audit. It distinguishes active implementation from archive-only migration candidates and from tests that are not yet release evidence. A closed PR is not treated as PASS merely because it was merged or closed.

## Canonical domain ownership

| # | Owner domain | Active issue | Canonical domain PR | File / runtime ownership and representative tests | Migration provenance | Dependencies / acceptance status |
|---:|---|---:|---:|---|---|---|
| 01 | Executive Command Center | #322 | #373 merged | `erp.html`; `supabase/functions/dlice-orders/index.ts` shared router hunks; `executive-approval-center.test.mjs`, `branch-task-notification-edge-contract.test.mjs`, `pos-reconciliation-evidence-contract.test.mjs`, `tests/runtime/dlice-orders-auth-action-probes.mjs`. | Executive approval migration `20261129104739` remains in the active source lineage. No new migration in #373. | Depends on Domain 15 workspace/access and Domain 18 ACL; consumes POS/Finance reconciled reads. Exact-head PR #373 merged; later Staging merge included its evidence files. |
| 02 | POS & Checkout | #323 | #452 merged | Shared `dlice-orders/index.ts` POS routes; archived POS source candidates and test candidates under `docs/migration-source-archive/20261130/` and `docs/test-source-archive/20261228/`; active contracts `pos-checkout-lifecycle-contract.test.mjs`, `pos-migration-provenance-contract.test.mjs`, `refund-request-atomic-migration.test.mjs`, `tenant-release-gate-contract.test.mjs`. | POS checkout lifecycle migration is active/applied. Historical candidates `20261129180000`, `20261130121101`, `20261130121103` remain archive-only; Owner assignment candidate `20261130121102` is not reactivated. | Depends on Domain 05 pricing/recipe and Domain 08 capacity; sends orders to Domain 03/04 and Finance. Split tender, HQ-wide manual payment and legacy Midtrans payment remain fail-closed. |
| 03 | Order Management | #324 | #284 merged | SQL drafts `ORDER_MANAGEMENT_WORKFLOWS_DRAFT.sql`, `ORDER_ROUTING_AVAILABILITY_DRAFT.sql`; active pgTAP `order_management_cancellation_cutoff.test.sql`, `order_management_workflows.test.sql`; Node contract `order-timezone-cutoff.test.mjs`. | Canonical applied versions include `20261129104922`, `20261216194403`, `20261216194408`, `20261216194411`, `20261216194413`. Modified/alias candidates are preserved in `docs/migration-source-archive/20261214/`, not executable. | Depends on POS branch authorization, Domain 08 capacity/timezone and Finance refund ledger. Cancellation, queue, cutoff, timeline, outbox and refund compensation tests are in current Staging. |
| 04 | Kitchen & Production | #325 | #484 merged | KDS/production acceptance: `kitchen-production-domain-acceptance.test.mjs`, plus current KDS lifecycle, prep SLA, station board, offline and production batch contracts. | No new migration in the final #484 contract-only delta; underlying KDS/production migrations remain in the active Staging baseline. | Depends on POS order dispatch and Domain 05 recipe/BOM. The latest Staging acceptance has dedicated kitchen/KDS contracts. |
| 05 | Menu & Recipe | #508 | #513 merged | `src/supabase-menu-recipe-adapter.mjs`; shared Edge router mapping; `menu_recipe_kitchen_rpc_parity.test.sql`, `product-catalog-publishing-edge.test.mjs`, `supabase-menu-recipe-adapter.test.mjs`. | `20261129050000_menu_recipe_workflows` is applied. Product publication active-product guard `20261129170000` is source-only pending and remains in the exact migration set. | Upstream of Domain 04 recipe production, Domain 02 checkout and Domain 06 inventory mapping. The guard is not claimed applied until explicit Staging approval. |
| 06 | Inventory & Warehouse | #327 | #469 merged | `src/supabase-inventory-catalog-adapter.mjs`; `inventory-owner-mapping-edge.test.mjs`; `supabase-inventory-catalog-adapter.test.mjs`; shared router mapping. | No new migration in the final #469 delta; stock, bin, valuation, UOM and replenishment migrations are already in current Staging. | Depends on Domain 05 approved product/catalog mapping and Domain 08 branch availability; feeds Domain 07 receiving and Domain 14 analytics. #469 is now merged to Staging. |
| 07 | Procurement & Supplier | #527 | #529 open (contract/documentation follow-up to merged #279) | `src/supabase-procurement-settlement-adapter.mjs`; `procurement-settlement-byte-verify` Edge Function and proof-validation module; `procurement_supplier_payment_settlement.test.sql`; `historical_cash_tender_finance_approval_gate.test.sql`; `procurement-settlement-byte-verify-contract.test.mjs`; Deno `proof-validation_test.ts`. The amount guard, metadata constraint and pgTAP assertion are already present in Staging commit `47e77489688e2af9f1889d3ac7e77100a7d4cf9f`; PR #529 retains the corrected source contract and release note. | Supplier verified-evidence migration `20261228120000` is source-only pending. Historical supplier invoice/AP/settlement source artifacts remain under `docs/migration-source-archive/2026-12-11/`. Redundant ACL pin `20261228190000` is archive-only and excluded. | Depends on Finance COA/AP, independent approval and POS/Order evidence. #529 fixes numeric amount validation and makes MIME/size metadata explicitly NOT NULL. No hosted migration apply. |
| 08 | Branch Operations | #329 | #487 merged | `scripts/qa/pos-online-sku-capacity-concurrency.sh`; `dlc_hq_shared_daily_sku_capacity.test.sql`; DLC-HQ address/finance/security evidence docs. | `20261222144721_dlc_hq_shared_daily_sku_capacity.sql` is active and already applied remotely. | Shared daily SKU capacity is 100 per SKU per day, combined across regular POS/online demand; reseller H-2 PO is excluded from that walk-in/regular-stock capacity. Capacity concurrency replay previously passed 100/100. |
| 09 | Delivery & Fulfillment | #330 | #478 merged | `reseller_delivery_pod_branch_revenue_recognition.test.sql`; `reseller-delivery-pod-schema.contract.test.mjs`; private POD storage and revenue recognition release doc. | `20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql` is source-only pending. | Depends on Domain 11 reseller payment lifecycle and Domain 08 branch fulfillment. Do not mark revenue recognition E6 complete until Finance reconciliation runs. |
| 10 | CRM & Loyalty | #331 | #486 merged | `crm-loyalty-cross-domain-acceptance.test.mjs`; current CRM segmentation and loyalty contracts. | No new migration in the final #486 contract delta; underlying CRM schema/migrations remain in the Staging baseline. | Depends on Domain 02 POS and Domain 03 orders; consumes reconciled customer/payment history. |
| 11 | Finance & Accounting | #332 | #474 merged | Shared `dlice-orders/index.ts` Finance actions; `reseller-payment-lifecycle-edge-contract.test.mjs`, `reseller-payment-lifecycle-schema.contract.test.mjs`, `reseller-payment-lifecycle-local.mjs`, default function ACL tests. | `20261223160000_reseller_payment_lifecycle_settlement_finance.sql` is source-only pending. | Depends on POS/Order and Procurement; Domain 09 Delivery/POD depends on Finance settlement. Runtime is only disposable local evidence until hosted authenticated E6. |
| 12 | HR & Workforce | #333 | #488 merged | Payroll clearing adapters and contracts: `payroll-finance-clearing-sql-contract.test.mjs`, batch execution/reconciliation, Finance adapter tests. Draft SQL remains under `docs/implementation/sql/`. | No approved production HR/payroll migration was introduced by #488. Payroll migration/RPC remains PARTIAL/GAP; draft SQL is not an executable migration. | Depends on Finance segregation-of-duties and role provisioning. Do not claim payroll E6 from draft SQL or contract-only evidence. |
| 13 | Franchise & Expansion | #334 | #491 merged | `docs/architecture/FRANCHISE_EXPANSION_DOMAIN_GAP.md`; `franchise-expansion-release-gate.test.mjs`. | No migration is authorized. | Explicit GAP/NOT BUILT contract only. Commercial terms, legal policy and tenant provisioning must be approved before implementation; no invented franchise behavior. |
| 14 | BI & Analytics | #335 | #489 closed, unmerged | #489 has no accepted changed-file set in the final Staging comparison; executive sales/read-model work that is already present is owned by Domain 01. | No migration accepted from #489. | Remains PARTIAL/GAP pending validated source lineage and reconciled Finance/operations datasets. Do not count a closed unmerged PR as BI implementation. |
| 15 | Admin & Access Control | #336 | #490 merged | `index.html`, `login.html`, `erp.html`; Indonesian business-language/workspace modules; `erp-business-language.contract.test.mjs`, permission matrix, position preview, login/operational separation contracts. | No new migration in #490; server-side ACL and shared permissions remain Domain 18. | Depends on Domain 18 server-side authorization and SaaS tenant boundaries. Login remains separate from the ERP operational workspace. |
| 16 | SaaS Tenant Management | #337 | #321 closed, unmerged | OIDC session broker source/tests are preserved in archive and security docs; no active Edge deployment is accepted from #321. | `20261216005000_staging_machine_session_issuance_audit.sql` is archive-only and is excluded from the 185-source migration baseline. | NOT BUILT for production release. Requires protected OIDC job, environment identity, A/B probes, fixture isolation and explicit Edge deployment approval. P01–P15 remains Domain 18/master workflow. |
| 17 | Integrations & Automation | #494 | #497 merged | Midtrans verified webhook/provider code, retired legacy payment endpoint, Xendit payout v3/reconciliation adapters; Midtrans/Xendit provider and redaction contracts. | No new active migration in #497; provider/Finance contracts depend on existing payment/ledger schema. | Depends on Domain 02 payment lifecycle and Domain 11 Finance. Secret redaction and provider signature verification remain mandatory; no provider API success is inferred from local simulation. |
| 18 | Quality / Compliance / Security | #339 | #517 merged (with #507 UI smoke fix) | Shared `dlice-orders/index.ts`/tenant permissions are integrated across domain PRs; global ACL/search_path, tenant release gates, OIDC archive disposition and browser smoke contracts. | `20261227162100` Owner branch-assignment forward hardening is source-only pending. `20261216005000` OIDC candidate remains archived. | Owns cross-domain ACL/RLS/security gates. P01–P15 is manual/read-only on trusted Staging; authenticated E6 remains separately gated. #306 was closed unmerged; its unique shared-router/security changes were reconciled into the merged domain PRs and current Staging. |

## Migration inventory and exact pending set

Read-only source inventory on current Staging: **185 unique active source migrations**.
Read-only remote history: **180 applied versions**.
Remote-only: **0**.
Source-only pending: **5**.

| Pending version | Domain owner | Meaning | Release state |
|---|---:|---|---|
| `20261129170000` | 05 Menu & Recipe | Active-product catalog publication guard | Pending |
| `20261223160000` | 11 Finance & Accounting | Reseller payment lifecycle / Finance settlement (#474) | Pending |
| `20261224120000` | 09 Delivery & Fulfillment | Reseller POD / branch revenue recognition (#478) | Pending |
| `20261227162100` | 18 Quality / Security | Owner branch-assignment forward hardening | Pending |
| `20261228120000` | 07 Procurement & Supplier | Verified supplier settlement evidence | Pending |

`20261222144721` DLC-HQ shared daily SKU capacity is already applied and is not pending. Archived candidates `20261129180000`, `20261130121101`, `20261130121102`, `20261130121103`, `20261216005000` and `20261228190000` are not executable migration files and must not be reactivated. Never edit `schema_migrations` manually or rewrite an applied migration under the same version.

## Exact-head acceptance status

| Candidate | Last verified status | Protected gates |
|---|---|---|
| Workflow PR #519 | The previous PR head had static checks, mutation audit, PostgreSQL backup/restore and 150-branch concurrency PASS; disposable replay was still running. The clean rebase and this crosswalk commit change the branch head, so those results are historical and are not inherited. Fresh exact-head CI is required for the new head. | P01–P15 and authenticated E6 were SKIPPED on the PR event. |
| Domain 07 PR #529 | The current Staging commit `47e77489688e2af9f1889d3ac7e77100a7d4cf9f` contains the amount guard, evidence metadata NOT NULL checks and pgTAP assertion. PR #529 now contains the source-level regression contract and release note; its clean exact-head CI must pass before merge. | P01–P15 and authenticated E6 were SKIPPED on the PR event. |

Protected Staging dispatch has not yet run. The final 184/185 workflow PR must pass fresh exact-head CI and be merged before trusted Staging read-only reconciliation can be dispatched. P01–P15 and E6 must not be reported as PASS until they execute on the same final Staging SHA.

## Dependency order

1. Domain 15 Admin & Access + Domain 18 Quality/Security establish role, tenant and server-side permission boundaries.
2. Domain 05 Menu/Recipe → Domain 04 Kitchen/Production; Domain 06 Inventory and Domain 08 Branch capacity provide stock/availability constraints.
3. Domain 02 POS → Domain 03 Order Management → Domain 10 CRM/Loyalty.
4. Domain 06 Inventory → Domain 07 Procurement → Domain 11 Finance → Domain 09 Delivery/POD.
5. Domain 17 Integrations consumes payment/Finance contracts; Domain 12 HR depends on Finance/role governance.
6. Domain 14 BI consumes reconciled operational/Finance data; Domain 13 Franchise remains blocked until policy approval.
7. Workflow PR #519 gates disposable replay, backup/restore, 150-branch preflight, protected P01–P15 and authenticated E6.

## Safety and non-claims

- No Production project, data or deployment was changed.
- No hosted migration apply/repair or manual `schema_migrations` edit was performed.
- No Auth identity, tenant membership, branch assignment, business transaction or release gate was mutated by this crosswalk.
- A PR merge, static contract PASS, disposable replay PASS, skipped protected job or archived SQL file is not a substitute for authenticated E6 and database reconciliation.
