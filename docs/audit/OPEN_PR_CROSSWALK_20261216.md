> **Current authoritative refresh (16 Dec 2026):** This file contains historical discovery notes and earlier counts. The live 51-PR status, corrected fully paginated file/migration/workflow/test counts, 18-domain owner map, issue routing and exact file-manifest links are maintained in [PR_CROSSWALK_LIVE_51_TO_18_20261216.md](PR_CROSSWALK_LIVE_51_TO_18_20261216.md). The complete path-level changed-file manifest for all 51 source PRs is [PR_FILE_MANIFEST_51_20261216.json.md](PR_FILE_MANIFEST_51_20261216.json.md). Do not use superseded counts below as current state.

# Open PR → 18-domain crosswalk — 2026-12-16

Repository: `dlice8888/dlice-landing-page`  
Snapshot: GitHub open-PR search + per-PR metadata + changed-file manifests + exact-head Actions runs, 2026-12-16.  
Staging baseline observed: `9abf573041fb9f6fbf3c3386bb16ae3c2f973185` (PR #310 merged).  
Purpose: classify all 51 open PRs before any merge, retarget, or close. This is a source inventory and disposition proposal, **not authorization to merge/close**.

## Executive result

- Original open-PR inventory: **51**. After creating the dedicated migration-provenance repair PR #311, current open count is **52**. Target: at most **18 canonical business-domain PRs**, plus explicitly separate test/governance/migration-reconciliation PRs. The 51-PR source inventory remains the basis for the domain crosswalk.
- 18 business domains are the only canonical owners. A PR is not a domain merely because it contains tests or workflow YAML.
- 3 open issues were found: #34 master PRD/workflow tracker, #170 staging/migration reconciliation, #45 authenticated positive E2E blocker. They are currently unassigned in GitHub. No separate open issue exists for each domain; issue ownership below is therefore mapped to these existing trackers rather than inventing 18 duplicate issues.
- Exact-head PR Actions runs inspected: all returned runs were completed/successful; several PRs returned no `pull_request` workflow run at all. “No run surfaced” is **not PASS**. CI success is not E6.
- The 18-domain target is not yet achieved. No PR was merged, closed, retargeted, or force-pushed during this inventory.

## Canonical 18-domain slots and intended single owner

| # | Canonical domain | Current candidate owner | Other PRs to absorb / split | Coverage assessment |
|---:|---|---|---|---|
| 1 | Executive Command Center | #163 | #162, #167; extract Executive-only changes from #164 | Candidate exists; #164 is a divergent parent/umbrella, not a second owner. |
| 2 | POS & Checkout | #181 | #161; POS-specific changes from #164; Finance settlement handoff stays explicit | Candidate exists; 34 migrations in #181 require source/history crosswalk before rebasing. |
| 3 | Order Management | #284 | #280, #127, #123; order-only changes from #164 | Candidate exists; #284 is the broadest current order lifecycle PR. |
| 4 | Kitchen & Production | #305 | #295; Kitchen-only changes from #164; coordinate #303 FG bridge | Candidate exists; #305 is stacked after Inventory bridge #303. |
| 5 | Menu & Recipe | #286 | #296; menu/BOM-only changes from #164 | Candidate exists; keep Owner-only BOM ACL and confidential recipe boundary. |
| 6 | Inventory & Warehouse | #298 | #299–#303; Inventory portions of #308 | Candidate exists; prefer the #298→#299→#300→#301→#302→#303 dependency chain, subject to duplicate migration resolution. |
| 7 | Procurement & Supplier | #309 | #304, #307, #308 unique scope, #279, #288, #225; procurement parts of #278 | Candidate exists but is stacked on duplicate-bearing #308. Rebase/port only after inventory/kitchen prerequisites are reconciled. |
| 8 | Branch Operations | **None** | Extract Branch Operations files from #246/#290/#164 | No isolated domain PR; do not treat umbrella diffs as a valid owner. |
| 9 | Delivery & Fulfillment | **None** | Extract Delivery files from #246/#290/#164; preserve delivery-proof storage tests currently referenced by other PRs | No isolated domain PR. |
| 10 | CRM & Loyalty | **None** | Extract CRM files from #246/#290/#164 and shared contracts | No isolated domain PR. |
| 11 | Finance & Accounting | #215 | #216, Finance-only portion of #217; coordinate AP/settlement with #279 and POS settlement with #181 | Candidate exists; Finance Controller approval, period-open and historical cash gates remain mandatory. |
| 12 | HR & Workforce | #146 | #238; HR/payroll portions from #246/#290/#164; #310 already merged to staging | Candidate is provider-specific/draft; Xendit payout must not be enabled without approved provider and E2E. |
| 13 | Franchise & Expansion | **None** | Extract Franchise files from #246/#290 | No isolated domain PR. |
| 14 | BI & Analytics | **None** | Extract BI files from #246/#290/#164 | No isolated domain PR. |
| 15 | Admin & Access Control | #285 | #297; Admin-only tests from #306/#289 | Candidate exists; ACL migration and effective-role tests must remain paired. |
| 16 | SaaS Tenant Management | #111 | #71, #117, #222, tenant isolation parts of #306 | Candidate exists; #111 is the direct-Staging OIDC source; #117 is a very stale main-based rebase. |
| 17 | Integrations & Automation | #107 | #223; integration-only provider/webhook adapters from #146/#181 | Candidate exists for runtime config; provider/webhook work needs explicit scope. |
| 18 | Quality / Compliance / Security | #289 | #104, #150, #160, #177, #290 reusable CI workflow changes, security-only portions of #306/#297 | Candidate exists; remove/assign Procurement/AP migrations to their actual domain owners. |

**Umbrella / promotion PRs:** #246 is the Staging→main branch promotion PR, not a nineteenth business domain. #164 is a multi-domain feature parent. #290 and #217 are main-based broad-history diffs whose apparent file totals greatly overstate their unique delta against current Staging. These cannot be merged wholesale or used as substitutes for domain PRs.

## Full 51-PR inventory

The “Files” link opens the complete authoritative changed-file list for that PR. Counts are from the PR file-list API, not inferred. Migration counts include every path under `supabase/migrations/`; workflow counts include every changed `.github/workflows/*.yml`; test counts include `supabase/tests` and `tests/`.

| PR | Primary domain owner | Base → head branch | Files / migrations / workflows / tests | Migration / file signal | Exact-head Actions evidence | Dependency / issue routing / disposition |
|---:|---|---|---:|---|---|---|
| [#309](https://github.com/dlice8888/dlice-landing-page/pull/309/files) | Procurement & Supplier | `fix/procurement-platform-owner-scope-20261215` → `fix/p2p-receiving-inventory-v2-20261216` | 11 / 2 / 2 / 5 | `20261215170000_procurement_receiving_inventory_v2.sql`; `20261216120000_procurement_qa_single_owner_technical_policy_approval.sql`; receiving E2E + QA Finance provisioning workflows | 3 runs SUCCESS | Base is #308 head. Keep as receiving candidate, but first remove duplicate migrations inherited through #308; PR body references #308. Issue #170 + #45. |
| [#246](https://github.com/dlice8888/dlice-landing-page/pull/246/files) | Quality / release coordination (non-domain promotion) | `main` → `staging` | 775 / 138 / 31 / 234 | Entire Staging branch delta; broad app, docs, migrations and workflow set | No PR run surfaced | Branch-promotion envelope only. Do not count as a domain implementation PR or merge until all 18 domain acceptance and release gates pass. Issue #34/#170. |
| [#308](https://github.com/dlice8888/dlice-landing-page/pull/308/files) | Inventory & Warehouse / Procurement dependency | `integrate/procurement-after-kitchen-20261215` → `fix/procurement-platform-owner-scope-20261215` | 18 / 9 / 1 / 7 | 9 migrations: warehouse/bin foundation, stocktake, UOM, bin transfer, replenishment, FG bridge, requisition tenant scope, KDS batch link, Platform Owner procurement scope | 3 runs SUCCESS | Base is #307. Eight of its nine migrations are byte-identical to the earlier #298–#307 stack under different timestamps; only `20261215155343_procurement_platform_owner_scope.sql` is unique. Port unique work, do not apply duplicate versions. Issue #170. |
| [#307](https://github.com/dlice8888/dlice-landing-page/pull/307/files) | Procurement & Supplier | `forward/kitchen-ticket-production-batch-link-20261215` → `integrate/procurement-after-kitchen-20261215` | 7 / 1 / 1 / 4 | `20261215220000_procurement_requisition_tenant_scope.sql` | 3 runs SUCCESS | Base is #305. Requisition migration is byte-identical to #304 and #308's `20261215155339` version. Prefer this branch over sibling #304 because it includes the runtime tenant-isolation test. Issue #170. |
| [#304](https://github.com/dlice8888/dlice-landing-page/pull/304/files) | Procurement & Supplier | `forward/kitchen-ticket-production-batch-link-20261215` → `forward/procurement-tenant-scoped-requisition-20261215` | 6 / 1 / 1 / 3 | Same `20261215220000_procurement_requisition_tenant_scope.sql` as #307; same blob SHA | 3 runs SUCCESS | Sibling alternative to #307 from the same #305 base. Candidate duplicate; retain only unique content if any after full diff review, then close as superseded only after port proof. Issue #170. |
| [#306](https://github.com/dlice8888/dlice-landing-page/pull/306/files) | SaaS Tenant Management / Security acceptance | `staging` → `test/staging-role-authorization-probes-20261215` | 4 / 0 / 1 / 3 | `staging-tenant-isolation-acceptance.yml`; tenant JWT probes | 6 runs SUCCESS | Direct staging branch; P01–P15 authorization test harness. Fold test harness into SaaS Tenant Management owner; Security owns shared acceptance contract. Issue #170. |
| [#296](https://github.com/dlice8888/dlice-landing-page/pull/296/files) | Menu & Recipe | `staging` → `forward/menu-recipe-owner-acl-acceptance-20261214` | 11 / 1 / 1 / 6 | `20261215130000_pin_tenant_account_resolver_execute_acl.sql` (shared exact blob also in #295/#297/#298) | 9 runs SUCCESS | Depends on menu implementation #286; body references #286. Move resolver ACL migration to one canonical security owner; keep Menu-specific ACL tests with #286. Issue #34/#170. |
| [#305](https://github.com/dlice8888/dlice-landing-page/pull/305/files) | Kitchen & Production | `forward/kitchen-finished-goods-inventory-bridge-20261215` → `forward/kitchen-ticket-production-batch-link-20261215` | 9 / 1 / 1 / 4 | `20261215223000_kitchen_ticket_production_batch_link.sql` | 3 runs SUCCESS | Base is #303. Depends on FG bridge; body references #303. Candidate Kitchen owner. Issue #170/#45. |
| [#298](https://github.com/dlice8888/dlice-landing-page/pull/298/files) | Inventory & Warehouse | `staging` → `forward/inventory-acl-boundary-acceptance-20261214` | 10 / 3 / 0 / 6 | `20261215130000_pin_tenant_account_resolver_execute_acl.sql`; `20261215150000_inventory_warehouse_bin_stock_bucket_replenishment.sql`; `20261215170000_inventory_stocktake_v2.sql` | 5 runs SUCCESS | Base of #299. Inventory foundation candidate; ACL migration duplicated with #295/#296/#297. Foundation migration also duplicated by #308 under a different timestamp. Issue #170. |
| [#295](https://github.com/dlice8888/dlice-landing-page/pull/295/files) | Kitchen & Production | `staging` → `forward/kitchen-fg-pos-boundary-acceptance-20261214` | 6 / 1 / 0 / 4 | Shared `20261215130000_pin_tenant_account_resolver_execute_acl.sql` | 5 runs SUCCESS | Standalone POS Finished Goods boundary contract; body references #297. Fold its Kitchen/Production assertion into #305; shared ACL migration must have one owner. Issue #170/#45. |
| [#303](https://github.com/dlice8888/dlice-landing-page/pull/303/files) | Inventory & Warehouse (Kitchen integration) | `forward/inventory-replenishment-request-20261215` → `forward/kitchen-finished-goods-inventory-bridge-20261215` | 6 / 1 / 1 / 2 | `20261215210000_finished_goods_inventory_v2_bridge.sql` | 3 runs SUCCESS | Base is #302. Inventory v2 Finished Goods bridge; exact duplicate of #308's `20261215155336` migration. Issue #170. |
| [#302](https://github.com/dlice8888/dlice-landing-page/pull/302/files) | Inventory & Warehouse | `forward/inventory-bin-transfer-lifecycle-20261215` → `forward/inventory-replenishment-request-20261215` | 6 / 1 / 1 / 2 | `20261215200000_inventory_replenishment_request.sql` | 3 runs SUCCESS | Base is #301; next in inventory chain. Exact duplicate of #308's `20261215155334` migration. Issue #170. |
| [#301](https://github.com/dlice8888/dlice-landing-page/pull/301/files) | Inventory & Warehouse | `forward/inventory-uom-approval-lifecycle-20261215` → `forward/inventory-bin-transfer-lifecycle-20261215` | 6 / 1 / 1 / 2 | `20261215190000_inventory_bin_transfer_lifecycle.sql` | 3 runs SUCCESS | Base is #300. Exact duplicate of #308's `20261215155331` migration. Issue #170. |
| [#300](https://github.com/dlice8888/dlice-landing-page/pull/300/files) | Inventory & Warehouse | `forward/inventory-v2-edge-stocktake-operations-20261215` → `forward/inventory-uom-approval-lifecycle-20261215` | 4 / 1 / 0 / 1 | `20261215180000_inventory_uom_conversion_request_approval.sql` | 3 runs SUCCESS | Base is #299; body references #299/#298. Exact duplicate of #308's `20261215155329` migration. Issue #170. |
| [#299](https://github.com/dlice8888/dlice-landing-page/pull/299/files) | Inventory & Warehouse | `forward/inventory-acl-boundary-acceptance-20261214` → `forward/inventory-v2-edge-stocktake-operations-20261215` | 3 / 0 / 1 / 0 | Edge Function `inventory-operations/index.ts`; quality workflow | 3 runs SUCCESS | Base is #298; body references #298. Inventory API layer, no migration. Issue #170. |
| [#297](https://github.com/dlice8888/dlice-landing-page/pull/297/files) | Admin & Access Control | `staging` → `fix/acl-pgtap-runner-contract-20261214` | 5 / 1 / 0 / 3 | Shared `20261215130000_pin_tenant_account_resolver_execute_acl.sql` | 5 runs SUCCESS | Body references #295. Keep ACL/pgTAP runner fixes with #285; merge only unique tests and do not duplicate migration. Issue #170. |
| [#284](https://github.com/dlice8888/dlice-landing-page/pull/284/files) | Order Management | `staging` → `forward/order-cancellation-refund-lifecycle-20261212` | 43 / 12 / 3 / 20 | Order queue cursor, branch failover, online-order idempotency forward fix, notification outbox; also contains Finance/AP/security migrations that need reassignment | 9 runs SUCCESS | Body references #289/#292. Candidate Order owner; extract non-Order migrations to Finance/Procurement/Admin owners. Issue #34/#170/#45. |
| [#287](https://github.com/dlice8888/dlice-landing-page/pull/287/files) | Inventory & Warehouse | `staging` → `forward/inventory-owner-tenant-catalog-mapping-20261212` | 6 / 0 / 0 / 4 | `supabase-inventory-catalog-adapter.mjs`, dlice-orders action probes | 9 runs SUCCESS | Body references #164; owner-authorized tenant inventory catalog mapping. Absorb into #298 inventory owner after shared Edge Function diff review. Issue #34/#170. |
| [#289](https://github.com/dlice8888/dlice-landing-page/pull/289/files) | Quality / Compliance / Security | `staging` → `reconcile/canonical-18-domains-20261212` | 47 / 7 / 13 / 11 (PR changed-file list at inventory start) | Seven migrations are Procurement/AP, server-only ACL and canonical tenant names; not Quality-owned | Prior head `3a3159b8`: 11 runs SUCCESS. New crosswalk head `a9d60a52`: 7 completed-success runs, 4 in progress, 1 pending; Finance provisioning contract passed but provisioning job SKIPPED. | Body references #279/#289/#290/#292/#285/#291. Governance PR and canonical ownership registry; keep Quality-only acceptance, split AP migrations to Procurement/Finance. This crosswalk file is added to this PR. Issue #34/#170. |
| [#216](https://github.com/dlice8888/dlice-landing-page/pull/216/files) | Finance & Accounting | `staging` → `fix/pos-historical-cash-finance-approval-gate-20261205` | 9 / 1 / 2 / 5 | `20261205100000_pos_historical_cash_finance_approval_gate.sql` | 5 runs SUCCESS | Finance Controller approval and prior-period guard. Absorb into #215 Finance owner after comparing same migration content in #279/#278. Issue #170. |
| [#285](https://github.com/dlice8888/dlice-landing-page/pull/285/files) | Admin & Access Control | `staging` → `forward/admin-default-acl-hardening-20261212` | 24 / 5 / 3 / 10 | server-only table grants, SECURITY DEFINER/search_path hardening, canonical tenant labels, public default table/sequence ACL | No PR run surfaced | Candidate Admin owner. Requires exact-head disposable replay and ACL tests; migration overlap with #289/#284/#290 must be reconciled. Issue #34/#170. |
| [#286](https://github.com/dlice8888/dlice-landing-page/pull/286/files) | Menu & Recipe | `staging` → `forward/menu-recipe-owner-catalog-adapter-20261212` | 3 / 0 / 0 / 2 | `supabase-menu-recipe-adapter.mjs`; Owner mapping contracts | 2 runs SUCCESS | Body references #164. Candidate Menu owner; absorb #296's Menu-specific tests. Issue #34/#170. |
| [#221](https://github.com/dlice8888/dlice-landing-page/pull/221/files) | Quality / Compliance / Security | `staging` → `audit/20261205-total-fnb-os-evidence` | 4 / 0 / 0 / 1 | PRD matrix, feature evidence ledger and total audit document | 2 runs SUCCESS | Body references #215/#216/#164/#175. Documentation/evidence, not business implementation. Absorb into #289 / #34/#170. |
| [#288](https://github.com/dlice8888/dlice-landing-page/pull/288/files) | Procurement & Supplier | `forward/staging-6abb78ef-finance-procurement-pos-20261211` → `forward/procurement-settlement-proof-bytes-20261212` | 10 / 0 / 1 / 2 | Supplier settlement proof-byte Edge Function + validation + adapter; draft SQL only under docs | 3 runs SUCCESS | Body references #279; base is #279 head. Absorb into #309 Procurement owner after proof-byte/tenant/retry contracts are retained. Issue #170. |
| [#279](https://github.com/dlice8888/dlice-landing-page/pull/279/files) | Procurement & Supplier (Finance AP dependency) | `staging` → `forward/staging-6abb78ef-finance-procurement-pos-20261211` | 26 / 6 / 3 / 8 | `20261212063325` invoice intake; `20261212063328` three-way AP; `20261212063330` supplier settlement; `20261212063333` historical cash gate; `20261212063335` AP tenant COA; `20261212070155` owner approver mapping | 10 runs SUCCESS | Body references #216/#225/#215. Newer AP migrations are not byte-identical to #225's older versions; compare semantics and live history. Historical cash gate is byte-identical to #278's version. Issue #170. |
| [#290](https://github.com/dlice8888/dlice-landing-page/pull/290/files) | Quality / CI infrastructure (not 767 unique domain changes) | `main` → `refactor/canonical-reusable-contract-jobs` | 767 / 136 / 30 / 230 (against main) | Against current `staging`, compare shows only 5 unique files: internal-table-deny, procurement-receiving, procurement-requisition, new reusable-node-contract, kitchen-KDS workflows; **no migration delta** | No PR run surfaced | Compare: 5 commits ahead / 18 behind Staging. Absorb the 5 reusable-workflow changes into Quality's workflow owner after checking triggers, permissions, secrets, environments, concurrency and required-check names. Issue #170. |
| [#160](https://github.com/dlice8888/dlice-landing-page/pull/160/files) | Quality / Compliance / Security | `staging` → `work/not-verified-65-remediation-20261128` | 5 / 0 / 0 / 3 | NOT VERIFIED remediation register and probes | No PR run surfaced | Tracking/evidence artifact only; merge content into #34/#289, not a separate domain implementation. Issue #34. |
| [#164](https://github.com/dlice8888/dlice-landing-page/pull/164/files) | Multi-domain source parent; no single domain owner | `staging` → `feat/executive-pos-order-workflows-20261128` | 210 / 41 / 4 / 81 | Executive/POS/Order/Kitchen/Menu/Inventory migrations and broad shared code | 9 runs SUCCESS | Child branches #162/#163/#161 target its head. Compare against current Staging: 370 commits ahead / 528 behind and 108 changed files. Decompose by domain; do not merge as one omnibus PR. Issue #34/#170. |
| [#162](https://github.com/dlice8888/dlice-landing-page/pull/162/files) | Executive Command Center (shared POS dependency) | `feat/executive-pos-order-workflows-20261128` → `feat/executive-pos-workflows-20261128` | 68 / 0 / 1 / 22 | Executive sales monitor and POS foundation contracts | 7 runs SUCCESS | Child of #164. Fold Executive-only unique work into #163; rebase only after parent dependency resolved. Issue #34. |
| [#278](https://github.com/dlice8888/dlice-landing-page/pull/278/files) | Quality / migration provenance (Finance + Procurement source recovery) | `staging` → `reconcile/staging-baseline-6abb78ef-20261211` | 9 / 6 / 1 / 1 | Historical cash gate, source-evidence hardening, default ACL and older procurement invoice/AP/settlement sources | 5 runs SUCCESS | Body references #216/#215/#225/#181. Migration port/provenance helper, not a separate business domain. Older procurement sources overlap #225; historical cash gate exact blob matches #279. Issue #170. |
| [#217](https://github.com/dlice8888/dlice-landing-page/pull/217/files) | Finance & Accounting (historical cash) | `main` → `fix/historical-cash-materiality-sql-guard-20261205` | 657 / 120 / 29 / 196 (against main) | Against current Staging, only 14 unique files: two manual cash workflows, 3 new historical cash migrations, docs/UI/Edge Function and tests | No PR run surfaced | Compare: 49 commits ahead / 422 behind Staging. Do not merge 657-file umbrella diff. Retain only 14-file unique cash-control delta into #215 after exact-head replay. Issue #170. |
| [#238](https://github.com/dlice8888/dlice-landing-page/pull/238/files) | HR & Workforce | `main` → `fix/expose-staging-hr-e2e-workflow-main-20261206` | 1 / 0 / 1 / 0 | `staging-hr-onboarding-e2e.yml` | No PR run surfaced | Body references #237. Fold protected HR E2E workflow into #146/HR owner; compare trigger and environment protection. Issue #34/#45. |
| [#146](https://github.com/dlice8888/dlice-landing-page/pull/146/files) | HR & Workforce (Payroll provider integration) | `feat/eight-domain-transactional-workflows` → `feat/xendit-payroll-payout-adapter-20261125` | 22 / 0 / 2 / 12 | Xendit payout v3, payroll finance clearing, provider/webhook reconciliation contracts | No PR run surfaced | Base branch has no matching open parent PR in this 51-item set. Keep provider disabled until approval, sandbox, webhook signature, ledger and settlement E2E are verified. Issue #34. |
| [#280](https://github.com/dlice8888/dlice-landing-page/pull/280/files) | Order Management | `staging` → `fix/reseller-fulfillment-date-regex-20261211` | 2 / 0 / 0 / 1 | Reseller H-2 fulfillment date validation in `dlice-orders/index.ts` | 9 runs SUCCESS | Fold into #284. H-2 interpretation remains a product decision; no silent cutoff choice. Issue #34. |
| [#127](https://github.com/dlice8888/dlice-landing-page/pull/127/files) | Order Management (Standard buyer payment proof) | `staging` → `feat/atomic-payment-proof-upload-20261121` | 13 / 3 / 2 / 4 | `20261121140000_order_expiry_payment_lifecycle.sql`; `20261121150000_atomic_customer_payment_proof.sql`; `20261121180000_supersede_stale_payment_attempts.sql` | 6 runs SUCCESS | Body references #125. Fold into #284; preserve private storage, ownership, atomicity and retry-safety. Issue #34/#45. |
| [#123](https://github.com/dlice8888/dlice-landing-page/pull/123/files) | Order Management (Standard buyer checkout) | `staging` → `feat/online-order-idempotency-20261121` | 8 / 1 / 2 / 2 | `20261121135000_atomic_online_order_idempotency.sql` | 6 runs SUCCESS | Body references #123/#125. Fold into #284; public route remains gated until approved routing release. Issue #34/#45. |
| [#215](https://github.com/dlice8888/dlice-landing-page/pull/215/files) | Finance & Accounting | `staging` → `fix/staging-historical-cash-backfill-workflow-20261204` | 18 / 5 / 2 / 8 | Historical cash fail-closed period, prior-period approval/posting, materiality, source evidence and default ACL migrations | 9 runs SUCCESS | Finance canonical candidate; absorb #216 and #217's 14-file unique delta. Backfill stays manual, Finance Controller-authorized and period-open. Issue #170. |
| [#163](https://github.com/dlice8888/dlice-landing-page/pull/163/files) | Executive Command Center | `feat/executive-pos-order-workflows-20261128` → `feat/executive-pos-approval-workflows-20261128` | 15 / 1 / 1 / 6 | `20261128110000_executive_command_center_persistence.sql`; Executive monitor/approval code and contracts | 8 runs SUCCESS | Child of #164. Candidate Executive owner; absorb #162 and E6 harness #167. Issue #34. |
| [#181](https://github.com/dlice8888/dlice-landing-page/pull/181/files) | POS & Checkout | `staging` → `feat/hq-manual-payment-pos-20261130` | 68 / 34 / 2 / 12 | HQ manual bank transfer/QRIS, Midtrans, tender/refund/settlement, receipt and POS migrations | 9 runs SUCCESS | POS canonical candidate; contains migration source archive and cross-domain Executive/Order/Menu/KDS/Admin files. Split by domain and compare 34 migration bodies against staging history before any rebase. Issue #34/#170. |
| [#161](https://github.com/dlice8888/dlice-landing-page/pull/161/files) | POS & Checkout | `feat/executive-pos-order-workflows-20261128` → `feat/pos-split-tender-ui-20261128` | 6 / 0 / 1 / 1 | Split-tender UI and offline replay contract | No PR run surfaced | Child of #164; fold into #181, preserve its unique split-tender contract. Issue #34/#45. |
| [#117](https://github.com/dlice8888/dlice-landing-page/pull/117/files) | SaaS Tenant Management (OIDC session broker) | `main` → `rebase/oidc-session-broker-on-staging-20261120` | 180 / 53 / 15 / 36 (against main) | Against current Staging, only 9 unique paths; OIDC broker migration is same blob as #111 | No PR run surfaced | Compare: 22 commits ahead / 1,228 behind Staging. Keep #111 as direct-Staging candidate; port any unique broker source from #117, then close only after exact-head tests. Issue #170. |
| [#225](https://github.com/dlice8888/dlice-landing-page/pull/225/files) | Procurement & Supplier | `staging` → `feat/procurement-supplier-invoice-intake-20261205` | 31 / 4 / 3 / 15 | Older PO approval, supplier invoice intake, three-way AP and settlement migration sources | No PR run surfaced | Compare its 4 migrations with newer #279 sources; 3 supplier/AP migration bodies differ. Keep unique business behavior, do not keep both versions as independent executable migrations. Issue #170. |
| [#222](https://github.com/dlice8888/dlice-landing-page/pull/222/files) | SaaS Tenant Management | `staging` → `test/tenant-b-profile-activation-pgtap-20261205` | 1 / 0 / 0 / 1 | Tenant B profile activation pgTAP | 4 runs SUCCESS | Body references #220. Fold into #111/#306 tenant acceptance; do not equate Tenant B with Reseller. Issue #170. |
| [#223](https://github.com/dlice8888/dlice-landing-page/pull/223/files) | Integrations & Automation (Midtrans status audit) | `staging` → `fix/track-midtrans-status-audit-source-20261205` | 3 / 0 / 1 / 1 | Read-only `midtrans-status-audit` Edge Function and contract | 3 runs SUCCESS | Keep read-only audit separate from authoritative settlement; absorb into #107/integration owner or POS adapter with explicit boundary. Issue #34. |
| [#177](https://github.com/dlice8888/dlice-landing-page/pull/177/files) | Quality / Compliance / Security | `main` → `feat/feature-evidence-six-gate-contract-20261129` | 1 / 0 / 0 / 0 | Feature acceptance evidence matrix JSON | No PR run surfaced | Fold evidence contract into #289/#34; evidence scoring cannot turn absent E6 into PASS. Issue #34. |
| [#167](https://github.com/dlice8888/dlice-landing-page/pull/167/files) | Executive Command Center (E6 acceptance) | `main` → `chore/staging-executive-approval-e6-harness` | 5 / 0 / 2 / 3 | Manual-gated Executive approval E6 workflow and authenticated runtime script | 2 runs SUCCESS | Body references #164. Absorb into #163; preserve manual mutation gate and actor evidence. Issue #34/#45. |
| [#150](https://github.com/dlice8888/dlice-landing-page/pull/150/files) | Quality / Compliance / Security | `feat/eight-domain-transactional-workflows` → `feat/quality-food-safety-supplier-capa-20261126` | 17 / 0 / 1 / 5 | Food safety, recall, supplier CAPA adapter/contracts; SQL currently under docs drafts | No PR run surfaced | Base branch has no matching open parent in this set. Retain only after creating official reviewed migration + pgTAP/RLS and domain E2E; supplier CAPA handoff references Procurement. Issue #34. |
| [#111](https://github.com/dlice8888/dlice-landing-page/pull/111/files) | SaaS Tenant Management | `staging` → `feat/staging-oidc-tenant-session-broker-20261120` | 11 / 1 / 2 / 3 | `20261120140000_staging_machine_session_issuance_audit.sql`; session broker Edge Function and claims | 3 runs SUCCESS | Body references #110. Direct-Staging candidate; migration SHA exactly matches #117. Fold #71/#222/#306 tenant fixtures/probes here or in #289 acceptance. Issue #170. |
| [#71](https://github.com/dlice8888/dlice-landing-page/pull/71/files) | SaaS Tenant Management | `staging` → `fix/staging-tenant-fixtures-20261103` | 8 / 1 / 2 / 2 | `20261108090000_atomic_tenant_audit_operations.sql`; staging tenant fixture workflows | 7 runs SUCCESS | Body references #64/#71. Fold fixture/JWT tests into #111/#306; preserve no-password fixture and fail-closed tenant boundaries. Issue #170/#45. |
| [#107](https://github.com/dlice8888/dlice-landing-page/pull/107/files) | Integrations & Automation | `staging` → `feat/staging-runtime-config-smoke-20261118` | 6 / 0 / 2 / 1 | Environment-validated Supabase runtime config, smoke and CORS workflows | 4 runs SUCCESS | Candidate Integration owner; split security-origin assertions into #289 if needed. Never expose service-role key in browser config. Issue #34/#170. |
| [#104](https://github.com/dlice8888/dlice-landing-page/pull/104/files) | Quality / Compliance / Security | `main` → `security/production-cors-contract-main-20261120` | 4 / 0 / 1 / 1 | Production Edge Function CORS fail-closed contract | 1 run SUCCESS | Body references #63. Keep as security-only contract within #289; production remains audit-only. Issue #34/#170. |

## Verified migration duplicate / version-alias register

The following exact blob comparisons were made using GitHub file SHA, not filename similarity alone:

| Logical migration | Source variants | Result |
|---|---|---|
| Tenant resolver execute ACL | #296/#298/#295/#297: `20261215130000_pin_tenant_account_resolver_execute_acl.sql` | All same blob SHA `ee0350b05cfdbf005be4fcbdb2e9eeeae4ffab53`; one canonical source only. |
| Inventory warehouse/bin/stock-bucket foundation | #298 `20261215150000_inventory_warehouse_bin_stock_bucket_replenishment.sql` vs #308 `20261215155325_inventory_warehouse_bin_stock_bucket_replenishment.sql` | Byte-identical SHA `73de50fffd2f2f9a9b377648c0219ddd954f9f14`; do not retain/apply both versions. |
| Inventory stocktake v2 | #298 `20261215170000_inventory_stocktake_v2.sql` vs #308 `20261215155327_inventory_stocktake_v2.sql` | Byte-identical SHA `965a89d8d981c95fb123397d7c0c612c2b6a3f33`. |
| Inventory UOM approval | #300 `20261215180000_inventory_uom_conversion_request_approval.sql` vs #308 `20261215155329_inventory_uom_conversion_request_approval.sql` | Byte-identical SHA `9b22a035eb0bd150d06cf8c19d86816a0c508ef3`. |
| Inventory bin transfer | #301 `20261215190000_inventory_bin_transfer_lifecycle.sql` vs #308 `20261215155331_inventory_bin_transfer_lifecycle.sql` | Byte-identical SHA `562ed2f353e87b7e79cdf21cf33bc9c83069c048`. |
| Inventory replenishment | #302 `20261215200000_inventory_replenishment_request.sql` vs #308 `20261215155334_inventory_replenishment_request.sql` | Byte-identical SHA `727d94b38f301595d821e0c977315d0b2d2e7891`. |
| Finished Goods Inventory v2 bridge | #303 `20261215210000_finished_goods_inventory_v2_bridge.sql` vs #308 `20261215155336_finished_goods_inventory_v2_bridge.sql` | Byte-identical SHA `ead02a4f75bb55c44caecbb3298c5c2a9f839cc7`. |
| Procurement requisition tenant scope | #307 `20261215220000_procurement_requisition_tenant_scope.sql`, #304 same filename, #308 `20261215155339_procurement_requisition_tenant_scope.sql` | All byte-identical SHA `059d9527693d7064debceee2a0a47fceaca88149`; retain one executable migration source/version. |
| Kitchen ticket → production batch link | #305 `20261215223000_kitchen_ticket_production_batch_link.sql` vs #308 `20261215155341_kitchen_ticket_production_batch_link.sql` | Byte-identical SHA `e0911a4c39f95eee45d9a601f5641c91605c0fec`. |
| Staging OIDC machine session audit | #111 and #117 `20261120140000_staging_machine_session_issuance_audit.sql` | Byte-identical SHA `dab97952c1b1818c64c00b62fb0535b1894b27b8`; #117 also has 1,228 commits of base drift vs current Staging. |

**Not identical / requires semantic diff:** #279's three Procurement supplier invoice/three-way AP/settlement migrations have different blob SHAs from #225's older timestamped versions. Do not label them duplicates or discard one without function/schema/ACL/test diff. #279's historical cash approval gate is byte-identical to #278's source version. #308's unique `20261215155343_procurement_platform_owner_scope.sql` is not in the #298–#307 chain and must be ported if #308 is superseded.

## Dependency graph confirmed from PR base/head branches

### Inventory → Kitchen → Procurement receiving stack

```text
#298 Inventory foundation
  └─ #299 Inventory operations API
      └─ #300 UOM approval
          └─ #301 bin transfer
              └─ #302 replenishment
                  └─ #303 Finished Goods ↔ Inventory v2 bridge
                      └─ #305 KDS ticket → production batch
                          └─ #307 procurement requisition integration
                              └─ #308 Platform Owner procurement scope (duplicate migration set)
                                  └─ #309 procurement receiving + QA Finance provisioning workflow
```

#304 is a sibling of #307 from the #305 base, carrying the same requisition migration body. Do not merge both branches. #308 re-adds eight byte-identical migration bodies under different timestamps and adds one unique Platform Owner scope migration. #309 is stacked on #308. Rebase/port plan must preserve the unique #308 Platform Owner scope and #309 receiving changes while retaining only one executable source/version for each logical migration.

### Executive/POS parent-child stack

```text
#164 multi-domain parent
  ├─ #162 Executive/POS foundation
  ├─ #163 Executive approval/persistence
  └─ #161 POS split-tender UI/offline replay
```

#164 is 370 commits ahead / 528 behind current Staging and differs by 108 files when compared with current Staging. Do not merge as one parent. Decompose unique Executive, POS, Order, Kitchen, Menu and Inventory changes into their canonical owners.

### Other base relationships

- #288 is based on #279 (Procurement settlement proof).
- #296 is based directly on Staging and body-references #286 (Menu ACL acceptance).
- #297 is based directly on Staging and body-references #295 (shared ACL test runner).
- #284 is based directly on Staging; contains mixed Order, Procurement/AP, Finance and shared security changes.
- #278, #215, #216, #279 and #181 are separate Staging-based historical-cash/Finance/Procurement/POS source streams; source checksums and applied migration history must be reconciled before integration.
- #111 is Staging-based; #117 is main-based. Their OIDC migration source is byte-identical. #117 compares 22 commits ahead / 1,228 behind current Staging, so do not merge its whole branch.
- #146 and #150 depend on `feat/eight-domain-transactional-workflows`, which is not the head of any PR in this 51-open-PR result. Identify its merged/closed parent lineage before rebase.
- #238, #167, #177 and #104 target `main`, not Staging; do not treat their green/no-run state as Staging acceptance.

## CI / workflow ownership

The exact-head run lookup used `event=pull_request`. Returned run totals:

- Runs surfaced and completed SUCCESS: #309(3), #308(3), #307(3), #304(3), #306(6), #296(9), #305(3), #298(5), #295(5), #303(3), #302(3), #301(3), #300(3), #299(3), #297(5), #284(9), #287(9), #289(11), #216(5), #286(2), #221(2), #288(3), #279(10), #164(9), #162(7), #278(5), #280(9), #127(6), #123(6), #215(9), #163(8), #181(9), #222(4), #223(3), #167(2), #111(3), #71(7), #107(4), #104(1).
- No `pull_request` run surfaced for #246, #285, #290, #160, #217, #238, #146, #161, #117, #225, #177, #150. Treat as **NOT VERIFIED**, not PASS.
- #310 is already merged to Staging and is outside the 51 open PRs. Its QA Finance provisioning workflow has not been proven dispatched by this crosswalk.
- All listed workflow names and trigger/permissions/environment contracts must be inspected before any workflow consolidation. In particular preserve `workflow_dispatch`, protected `staging` Environment, explicit confirmation inputs, fixed project/branch guards, OIDC, least-privilege permissions, concurrency, artifacts and required-check contexts.
- Do not delete/replace workflows merely because multiple files share `quality-checks.yml`; the five unique #290 workflow deltas need a contract-preserving reusable workflow migration and exact-head run before replacement.

## Issue ownership and traceability

| Existing open issue | Accountable scope | PRs routed here |
|---|---|---|
| [#34 — FnB OS implementation tracker](https://github.com/dlice8888/dlice-landing-page/issues/34) | Master owner for all 18 canonical domains, canonical PR assignment, PRD row and progress score | All 51 PRs; domain candidate and disposition must be updated here. |
| [#170 — Staging acceptance & migration reconciliation](https://github.com/dlice8888/dlice-landing-page/issues/170) | Every migration source/version/checksum, base dependency, exact-head replay, RLS/ACL and staging evidence | Every PR with migrations; also #289/#290/#246 integration and workflow contracts. |
| [#45 — Staging QA fixtures and positive E2E](https://github.com/dlice8888/dlice-landing-page/issues/45) | Authenticated KDS/POS/Stock/Offline and Procurement/Receiving positive E2E, fixtures, artifacts and persisted reconciliation | #309/#305/#295/#284/#127/#123/#238/#167/#161/#71 and the final domain acceptance journeys. |

GitHub shows all three issues currently unassigned. Project accountability remains the D’Lice Project Owner; do not invent a reviewer or assign an unverified GitHub account. PR-body references such as #308, #305, #164 or #279 are PR references/dependency links, not separate open issue owners.

## Disposition plan — no merge/close yet

1. **Inventory source is complete:** 51/51 PRs have metadata, branch base/head, changed-file count, migration/workflow/test count, and a direct changed-files URL. The table above maps each to one canonical owner or explicitly marks the missing-domain/umbrella status.
2. **First resolve exact duplicate migration families:** shared tenant resolver ACL; eight #308 aliases; requisition tenant scope (#304/#307/#308); OIDC audit (#111/#117). One logical migration must have one canonical executable version; do not alter applied migration history or manually edit `schema_migrations`.
3. **Resolve Procurement source evolution:** compare #225 vs #279 function/schema/ACL behavior and source hashes; retain latest safe behavior only after test parity; preserve unique #308 Platform Owner scope and #309 receiving.
4. **Decompose large parents:** #164 into Executive/POS/Order/Kitchen/Menu/Inventory; #284 into Order/Finance/Procurement/Admin; #181 into POS plus explicitly assigned cross-domain files; #289 into Quality vs Procurement/AP migration ownership.
5. **Reconcile old-base PRs:** #290/#217/#117 against Staging using compare results, not PR changed-file totals against main. Rebase only after unique paths and commit ancestry are understood.
6. **Fill five missing dedicated domains:** Branch Operations, Delivery & Fulfillment, CRM & Loyalty, Franchise & Expansion, BI & Analytics. Extract unique paths from umbrella source branches; do not create new PRs until a canonical owner branch is selected and all files/dependencies are isolated.
7. **Consolidate CI/workflows within the 18 domain owners:** retain manual staging E2E and release security workflows as acceptance jobs owned by their domain. Preserve all gates and required-check names.
8. **Only after file/migration/test equivalence is proven:** retarget/merge canonical PRs in dependency order; close duplicates only after their unique files/commits/tests are demonstrably present in the receiving owner PR and exact-head checks pass.


### Governance PR #289 — crosswalk commit and exact-head CI snapshot (16 Dec 2026)

- Initial crosswalk commit: `a9d60a52847c086e08b2833c4801b5cd3ccc2f21`. A subsequent audit clarification commit is being written with this update; refresh Actions against the resulting branch head before any merge.
- Before this final clarification, comparison of current `staging` against the PR branch showed 89 commits ahead / 1 behind and 48 changed paths. This is a near-current governance branch, but exact-head tests still govern acceptance.
- The prior exact-head Actions snapshot for commit `a9d60a52` had 7 runs completed SUCCESS, 4 IN_PROGRESS and 1 PENDING. Do not treat that as the final state of the subsequent clarification commit.
- The QA Finance Controller workflow's contract-tests job completed SUCCESS, but the `provision-qa-finance-controller` job was SKIPPED on the pull_request event. This is not account provisioning and is not E6 evidence.
- At that prior snapshot, disposable migration replay, quality checks, REST deny runtime and 150-branch concurrency were still running/pending. Refresh final status against the latest commit before any PR disposition.

## Explicit non-actions

No PR was merged or closed, no base branch was changed, no migration was applied, no staging business data was mutated, no Production resource was changed, and no release gate was opened during this crosswalk. `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain in force.

**Crosswalk completion definition:** 51/51 PR metadata and changed-file inventories mapped; 18 canonical owner slots defined; duplicate migration aliases identified and byte-compared where stated; dependency edges recorded from branch ancestry; issue routing mapped. The *consolidation itself* is still pending until unique source content is ported, exact-head tests rerun, and all 51 source PRs receive a verified final disposition.


## Implementation update — migration identity and Staging provenance correction (16 Dec 2026)

### Key distinction: identical SQL content does not mean interchangeable migration identity

A read-only query of the Staging migration history confirmed versions `20261215155325`, `20261215155327`, `20261215155329`, `20261215155331`, `20261215155334`, `20261215155336`, `20261215155339`, and `20261215155341` are already applied. Their stored names identify the corresponding Inventory v2, stocktake, UOM, bin transfer, replenishment, Finished Goods bridge, Procurement requisition scope and Kitchen batch-link SQL. Version `20261215155343` is also applied for the unique Platform Owner requisition-scope migration.

The eight SQL blobs are byte-identical to earlier PR source files under different timestamps, but Staging records the `553xx` migration identities. Deleting those eight source files would leave applied migration history without matching source files. The prior cleanup commit series temporarily removed the files; this was detected during the same reconciliation before any merge or DB mutation.

### Corrective action completed

- Restored all eight exact source files to branch `fix/procurement-platform-owner-scope-20261215` from the still-intact #309 child branch.
- Each restored file's Git blob SHA matches the original applied SQL blob.
- The unique `20261215155343_procurement_platform_owner_scope.sql` remains present.
- No canonical/unapplied migration was added to Staging; no `schema_migrations` row was modified; no migration was applied or reverted.
- Restoration commits:
  - `1ba5b9563566d1ffc8b9cbf63f1f0385be5c0353`
  - `5174ea2e2401a36c327d3f7b80af6a8cb0f114ae`
  - `db0255dbed06f4612ca0664e2eeeb06bc2dee2f6`
  - `83d501218ba6cb5f8d828e55b15d8bb56b1a004d`
  - `4215a1e503cee2c4a03f4ca5df35ecf848b2cbe9`
  - `925da4f96307049c8346775f88d1d68782486a9c`
  - `0f1c9368fddb44db6c041bfa4c26f2797b49f3cd`
  - `1f00bf82f7f1b401e7789b2671590dd2ec37cf46`

### Remaining deduplication decision

The earlier-timestamp copies under PR #298/#300/#301/#302/#303/#305/#307 are separate source candidates on their respective PR branches. They are not to be merged as additional migration versions if their SQL is byte-identical to the already-applied `553xx` source. They must be removed from the final canonical executable migration tree or retained only as non-executable historical documentation, while preserving the actual `553xx` source identities. That requires refreshing/rebasing the dependent PR chain and rerunning disposable replay; do not simply merge the old branches.

### Exact-head CI and dependency state

- #308 latest head after restoration must be refreshed from GitHub before acceptance.
- Earlier #308 CI snapshot after the initial removal had Free quality checks pending, disposable migration replay in progress, read-only tenant acceptance in progress, and a separate `staging-e6-fixture-cleanup.yml` failure with no jobs returned by the connector.
- #309's prior exact-head CI PASS predates the base cleanup/restoration and is stale for the current dependency graph.
- #309 must incorporate the corrected #308 base and pass fresh exact-head replay, quality, ACL/RLS and authenticated receiving E2E before any merge.
- No PR merge or close is permitted until the executable source tree and Staging migration history have a one-to-one version match.


### Latest post-correction checkpoint

- #308 branch head: `1f00bf82f7f1b401e7789b2671590dd2ec37cf46`. All eight applied migration source files (`55325` through `55341`) plus unique `55343` were fetched successfully from that exact branch head.
- #308 current push CI: disposable local Supabase replay `IN_PROGRESS`; read-only P01–P09 tenant acceptance `IN_PROGRESS`; free quality checks `PENDING`; independent E6 fixture-cleanup workflow `FAILURE`.
- #289 current crosswalk/acceptance head: `f080002416e4cddc4ce613ebfacefce8cff90ab8`. Exact-head workflow runs are underway; contract-tests for QA Finance are `SUCCESS`, while the real provisioning job is `SKIPPED` (no QA Finance account was provisioned by this PR run).
- #309 remains on head `f9c95ed2cf6fe943f273f625b7a260525e55bd1d`; GitHub compare against its updated base reports 30 ahead / 16 behind. Its previous successful CI is stale and does not certify the restored #308 base.
- Current merge eligibility: **none established**. Do not merge/close any source PR until its unique changes are ported, exact-head CI is complete with no required skipped/blocked jobs, and migration provenance has no unresolved source/history mismatch.

- Subsequent poll for #308 exact head `1f00bf82f7f1b401e7789b2671590dd2ec37cf46`: read-only Staging tenant acceptance completed `SUCCESS`; its job had no failed or skipped steps. Disposable migration replay remains `IN_PROGRESS`; Free quality checks remain `PENDING`. The separate fixture-cleanup workflow remains `FAILURE`. This proves only the read-only P01–P09 acceptance job, not migration replay or E6.

### CI detail — exact heads polled 16 Dec 2026

- #308 `1f00bf82f7f1b401e7789b2671590dd2ec37cf46`: P01–P09 read-only Staging acceptance `SUCCESS`; its workflow job had zero failed/skipped steps. Free quality job: 93 steps `SUCCESS`, 0 failed, 0 skipped, 1 still in progress. Disposable local migration replay is still in progress. Separate fixture-cleanup workflow failed.
- #289 `046cad5bba47662ca045ee451eb880e5a25acb64`: 7 workflow runs completed successfully (feature/Midtrans, server-only ACL, Kitchen KDS offline, backup restore drill, Procurement requisition and Procurement receiving contracts; QA provisioning workflow's contract-tests job succeeded). 4 runs remain in progress (REST deny runtime, quality, disposable migration replay, 150-branch concurrency) and CRM disposable replay is pending. In the QA provisioning workflow, `contract-tests=SUCCESS` but `provision-qa-finance-controller=SKIPPED`; no Finance Controller account provisioning is evidenced.
- These are partial CI results, not an all-checks PASS. Do not merge the crosswalk governance PR or any domain PR until all required exact-head jobs complete and Staging data-level E6 is independently demonstrated.

## Additional migration-provenance PR created after the 51-PR inventory

- [#311 — Migration & Reconciliation: restore applied Staging migration sources](https://github.com/dlice8888/dlice-landing-page/pull/311)
- Base: `staging`; head: `fix/staging-migration-provenance-20261216`; exact head `3b4c21f6bc937d5a83a224ee265c091bc36f8570`.
- 9 SQL files, 2,248 additions, 0 deletions. The files are the exact source identities for the nine migration versions already present in Staging history (`55325` through `55343`).
- This is an explicitly separate migration-provenance/reconciliation PR, not a nineteenth business domain. It is Draft/open, not merged. No CI runs had surfaced at first poll; refresh exact-head Actions before disposition.
- #311 must be merged only if disposable replay proves these files are already applied in the target database and source/history coverage is restored without reapplying or changing schema/data. If clean replay fails due missing prerequisite migrations, keep blocked and port the prerequisite source files first.

### PR #311 exact-head CI remediation

- Initial #311 quality check failed only at the migration/documentation coverage guard because the new migration-only PR did not yet include a release note. Added `docs/release/2026-12-16-staging-migration-provenance.md` with the exact nine-version mapping, domain ownership and post-merge invariants.
- Corrected #311 head: `429e0731b9d139e50d2cb96d26950c85a02f3682`.
- New exact-head PR CI is queued/pending for Feature acceptance, Free quality checks and disposable local Supabase migration replay. Push-triggered Free quality checks are pending; the independent E6 fixture-cleanup workflow again reported FAILURE.
- The initial quality failure is not a passing result; only the follow-up exact-head run can establish whether the documentation guard is fixed. Migration replay has not yet completed.

### Provenance follow-up — Procurement receiving and QA policy migrations

A further read-only comparison found Staging history versions `20261215164142` (`procurement_receiving_inventory_v2`) and `20261215164648` (`procurement_qa_single_owner_technical_policy_approval`). PR #309 currently contains SQL source filenames with different prefixes (`20261215170000_...` and `20261216120000_...`). Those exact source paths are absent from `staging`, and the original applied-version source files (`164142` / `164648`) have not been recovered. Do not rename/copy the current PR #309 files as if they were exact originals; this could introduce a new migration identity and re-run DDL. Recover the original source commit or explicitly prove the intended migration-repair path before merging #309.

### Latest CI checkpoint after migration-provenance repair

- #308 exact head `1f00bf82f7f1b401e7789b2671590dd2ec37cf46`: read-only P01–P09 acceptance SUCCESS; Free quality checks SUCCESS; disposable local Supabase migration replay SUCCESS. The separate push-associated E6 fixture-cleanup run reports FAILURE with no jobs returned; its workflow is manual-dispatch-only, so this is not a test job PASS and remains a workflow event anomaly to diagnose.
- #311 exact head `429e0731b9d139e50d2cb96d26950c85a02f3682`: Free quality checks SUCCESS; Feature acceptance/Midtrans SUCCESS; Kitchen KDS offline contract SUCCESS; QA Finance provisioning contract-tests SUCCESS while actual provisioning job SKIPPED; disposable migration replay and CRM disposable replay remain IN_PROGRESS.
- #311 remains Draft/open. No migration has been applied to Staging. No transaction or stock test data has been written. The two #309 version mismatches and remaining Staging source/history gaps are unresolved.

## Latest implementation update — Procurement migration source normalization and ACL/fixture fixes

### Applied Procurement migration source identity

Read-only Staging migration history confirms:
- `20261215164142` / name `procurement_receiving_inventory_v2`
- `20261215164648` / name `procurement_qa_single_owner_technical_policy_approval`

The deployed SQL blobs from the #309 candidate were preserved byte-for-byte, but the candidate filenames used different timestamp prefixes (`20261215170000` and `20261216120000`). To prevent those names being treated as new unapplied migrations:
- Added canonical source files to #311 using the applied Staging version prefixes `20261215164142` and `20261215164648`.
- Verified their blob SHAs exactly match the original #309 candidate SQL blobs: `142799624e0dfea91e375d07408837ef55f48aeb` and `ece1455b79dace214eb9b9377b5ebacd9e435dab`.
- Removed the two differently timestamped files from #309's diff. Its changed-file count is now 9; receiving SQL migrations are owned by #311.
- #309 now depends on #311 for those already-applied migration source identities and on #308 for the Inventory v2 foundation.

### CI failure remediation

Previous #311 exact-head CI logs exposed:
1. Resolver ACL regression: `pos_resolve_tenant_account_type(uuid)` inherited PUBLIC EXECUTE after CREATE OR REPLACE. Added forward-only migration `20261216180000_explicit_tenant_resolver_execute_acl.sql` to revoke PUBLIC/anon while retaining authenticated EXECUTE.
2. Global ACL test was too broad: it now explicitly exempts only the single intended authenticated resolver; the dedicated resolver test continues to assert anon denied and authenticated allowed.
3. Procurement pgTAP fixture created an inventory item but omitted the required explicit tenant mapping. Added a fixture row to `tenant_inventory_catalog` with `owner_approved_explicit`, evidence reference, and the fixture Owner as mapper.

### Current PRs and exact-head evidence (16 Dec)

- #311 head: `a5de4bbc78018416ce4b12742164ed8b7e78a194`; Draft/open, base `staging`; 15 changed files.
- #311 Free quality checks: SUCCESS; Feature acceptance/Midtrans: SUCCESS; Kitchen KDS offline contracts: SUCCESS; QA Finance provisioning contract workflow: SUCCESS, but actual provisioning job is SKIPPED (not an account-creation pass).
- #311 disposable local Supabase migration replay and CRM disposable replay are still IN_PROGRESS at this checkpoint. Do not claim full replay/pgTAP pass until complete.
- #309 head: `fe6f481d296785eee372bcdf5252217de7f65ade`; Draft/open; 9 changed files; base remains #308 branch `fix/procurement-platform-owner-scope-20261215`; 32 commits ahead / 16 behind base. Its feature acceptance and static quality checks have completed SUCCESS; CRM disposable replay is still IN_PROGRESS.
- No merge/close has been performed. No Staging DDL or transaction/test-data mutation has been performed in this phase.

### Additional CRM pgTAP failure and fixture correction

The first #311 CRM disposable replay after the ACL/catalog fixture fixes completed all migrations and schema checks, and the ACL tests now pass. It then failed at the Procurement requisition approval fixture: the test used an active tenant-owner profile but omitted the server-controlled `app_metadata.platform_owner=true` claim required by the already-applied `55343` Platform Owner guard. The production guard was not weakened. The fixture was corrected to set the claim only for its two synthetic Owner identities. Commit: `1cd6324d7a524c841579a644d86940edc418bbd2`.

Current #311 head: `1cd6324d7a524c841579a644d86940edc418bbd2`; 16 commits ahead of Staging. Fresh exact-head workflow results have not yet appeared at the time of this update. Prior-head CRM replay is FAILURE (before this fixture correction); prior-head quality, Feature/Midtrans and Kitchen contracts are SUCCESS. Prior-head migration replay is still IN_PROGRESS. Do not reuse prior-head results as proof for the corrected head.

### Canonical migration ownership — deduplication across PR #298–#309

The applied migration source files and the single new tenant-resolver ACL migration are now centralized in #311. The following candidate timestamp aliases were removed from the relevant source/dependent PR branch heads (#298–#309); their SQL source identity is retained only in #311 under the Staging-applied version where applicable:

- `20261215130000_pin_tenant_account_resolver_execute_acl.sql` — canonical ACL migration retained in #311 from #298; exact source blob SHA `ee0350b05cfdbf005be4fcbdb2e9eeeae4ffab53`. It is not in Staging history yet and will be the one new ACL migration after approval.
- `20261215150000_inventory_warehouse_bin_stock_bucket_replenishment.sql` → applied identity `20261215155325`.
- `20261215170000_inventory_stocktake_v2.sql` → applied identity `20261215155327`.
- `20261215180000_inventory_uom_conversion_request_approval.sql` → applied identity `20261215155329`.
- `20261215190000_inventory_bin_transfer_lifecycle.sql` → applied identity `20261215155331`.
- `20261215200000_inventory_replenishment_request.sql` → applied identity `20261215155334`.
- `20261215210000_finished_goods_inventory_v2_bridge.sql` → applied identity `20261215155336`.
- `20261215220000_procurement_requisition_tenant_scope.sql` → applied identity `20261215155339`.
- `20261215223000_kitchen_ticket_production_batch_link.sql` → applied identity `20261215155341`.
- `20261215155325` through `20261215155343` source files were also removed from #308/#309 branch diffs; #311 is the sole owner of the applied source files.
- The two Procurement migrations remain only in #311 at their applied Staging version prefixes `20261215164142` and `20261215164648`; the candidate timestamp paths were removed from #309.

This prevents source branches from reintroducing duplicate migration versions during sequential merges. PR #311 is the migration/reconciliation owner; domain PRs carry Edge/API/UI/workflow/tests/docs only. Preserve this ownership when updating stacked PR bases.

### ACL pgTAP conversion

The migration replay and CRM replay reached all schema/data tests, and the only remaining failure was the pg_prove parser treating two historical PL/pgSQL `DO` regression blocks as TAP files with no plan. Ported the four assertions for `20261212190957` and the three assertions for `20261212191158` to pgTAP files with explicit `plan()`, `finish()`, and rollback. The tenant resolver test still requires anon denied and authenticated allowed; the SECURITY DEFINER test still requires exactly one authenticated function. No security assertion was removed.

- Latest #311 head after TAP conversion: `f34e944aaa44ab83301ccc7d4d6069b8c2b7bf0a`.
- Fresh exact-head CI results have not yet been returned. Prior #311 head had quality, Feature/Midtrans, Kitchen KDS and QA provisioning contract tests SUCCESS; both disposable replay workflows failed only at the two TAP parser cases. The prior CRM log shows all 38 SQL test files passed except the two parser-only cases; Procurement approval test passed.

### Stacked PR unique-change crosswalk and merge order

- #304 is a true superseded sibling of #307 after content comparison: release note, PO approval pgTAP, requisition-scope pgTAP and Node contract test are byte-identical in both branches. #307 additionally contains the Kitchen workflow contract and the explicit tenant inventory catalog fixture in the procurement tenant-isolation runtime test. No unique #304 file/change remains; mark #304 for closure only after #307 is merged and its unique change set is present in Staging.
- #297's unique release note was copied to #311; its resolver migration and two pgTAP conversions are also now in #311. #297 has no remaining unique code change and is a superseded security/migration PR; close only after #311 merges.
- #295 retains unique Finished Goods POS sales boundary acceptance; #296 retains unique Menu/Recipe Owner ACL, CORS origin reconciliation and related contracts; #298 retains Inventory foundation ACL/schema tests; #299 retains Inventory Operations Edge API; #300 retains UOM request/approval Edge and contracts; #301 retains bin transfer Edge/contracts; #302 retains replenishment Edge/contracts; #303 retains Finished Goods mapping bridge Edge/contracts; #305 retains Kitchen ticket-to-production-batch Edge authorization and contracts; #307 retains Procurement requisition tenant-scope contracts and runtime tenant fixture; #308 retains Platform Owner requisition scope guard, test expectations and read-only tenant acceptance; #309 retains P2P receiving Edge, E2E and QA workflow.
- The migration-source removals intentionally make downstream PR test contracts reference canonical source files that are now owned by #311. Therefore #308's new exact-head quality run failed at `tests/contracts/procurement-requisition-tenant-scope.test.mjs` with ENOENT for canonical `20261215155339`; this is a dependency-order failure, not missing source. After #311 is merged, update the stacked branch trees to include the already-merged canonical migration files (without re-adding them as PR diffs) and rerun exact-head CI.
- #308 head after migration centralization: `13510f7eeb94cd6bd4bff030b1e936906d4f7bef`; Feature/Midtrans SUCCESS, quality FAILURE at the missing canonical source contract, CRM replay IN_PROGRESS. Its earlier quality/replay PASS on pre-dedup head is stale.
- #309 head after migration centralization: `f9ed386273f5409333e6585e47b0ebb0b92c435c`; exact-head quality, Feature/Midtrans and CRM replay were IN_PROGRESS at last poll. Base remains #308 branch; compare is still stacked and needs branch synchronization after #311.
- #311 latest head after pgTAP conversion and security docs: `3ada50c4dc7242cc99f20fc3aefd1a4a34656dde`. Exact-head quality, Feature/Midtrans, Kitchen KDS and QA provisioning contract jobs are SUCCESS; disposable migration replay and CRM replay remain IN_PROGRESS. The real QA Finance provisioning job is not executed on pull_request and must not be counted as provisioned.

### Staging read-only ACL baseline

A direct read-only query against Supabase Staging (`higoadrzxnhzbbwhdbmh`) reports:
- `anon_can_execute=false`
- `authenticated_can_execute=true`
- `service_role_can_execute=false`
- `schema_migrations` has no row for version `20261215130000`.

Thus the current Staging effective ACL already matches the intended resolver contract even though the source migration is not recorded as applied. The migration is retained as an idempotent source/provenance pin to keep disposable replay and Staging privilege behavior deterministic. Do not interpret this as a current Staging ACL exposure; no ACL change has been applied in this phase.

### Exact-head #311 validation after pgTAP conversion

For head `3ada50c4dc7242cc99f20fc3aefd1a4a34656dde`:
- Free quality checks: SUCCESS.
- Feature acceptance/Midtrans: SUCCESS.
- Kitchen KDS offline contracts: SUCCESS.
- CRM/HR/eight-domain disposable replay: SUCCESS — **38 SQL test files, 2,033 pgTAP assertions/tests, all successful**.
- Disposable local migration replay: still IN_PROGRESS at last poll; do not claim a full migration replay PASS until this job completes.
- QA Finance provisioning workflow: contract job SUCCESS; manual account-provisioning job is skipped by design on pull_request. No account provisioning is claimed.

### #311 disposable migration replay failure and correction

The exact-head #311 migration replay completed all migrations and pgTAP tests but failed the repository's local Procurement tenant-isolation runtime probe. The database log showed `inventory_item_not_found_or_tenant_mapping_inactive`: the legacy Staging runtime fixture inserted a global inventory item but omitted its required tenant catalog mapping. This was the same fixture gap already corrected in the newer #307 runtime test.

Ported the #307 runtime fixture change byte-for-byte into #311: create an explicit `tenant_inventory_catalog` mapping for the foreign-tenant fixture with `mapping_source='owner_approved_explicit'`, an auditable evidence reference, and the foreign Tenant Owner as mapper. No production code authorization was weakened; the negative cross-tenant test remains fail-closed. Commit: `d82f64902094499c6490fc1d5ee1c04f10898027`.

Previous #311 head `3ada50c4dc7242cc99f20fc3aefd1a4a34656dde` results:
- CRM/HR/eight-domain disposable replay SUCCESS: 38 files / 2,033 tests.
- Quality, Feature/Midtrans and Kitchen contracts SUCCESS.
- Migration replay FAILURE only at the local procurement isolation runtime fixture (migration application and SQL test suite completed).
Fresh exact-head CI is required for the corrected head; do not reuse the prior migration replay result.

## Staging merge and migration apply — 16 Dec 2026

### PR #311 merged

- PR #311 merged into `staging` at `9ee9ac5ae36f47ae41052cc6eecfda2ec699b70e`.
- All 12 migration source files were verified present on the Staging branch after merge: the 11 already-applied versions (nine `553xx` and two Procurement `164142/164648`) plus the resolver ACL pin source.
- Read-only Staging history still showed 11/11 already-applied source versions, no duplicate SQL execution, and the resolver ACL pin not yet applied. The effective ACL already matched the intended contract (anon=false, authenticated=true, service_role=false).
- Applied the idempotent resolver ACL pin to Staging using the Supabase migration operation. Database history recorded version `20261215190335`, name `20261215130000_pin_tenant_account_resolver_execute_acl`. Read-only verification after apply remained anon=false, authenticated=true, service_role=false.
- The source filename in the just-merged PR was `20261215130000_...`, but the database recorded `20261215190335`. To avoid a source/history mismatch and accidental reapply, created PR #312 to rename the source file to `20261215190335_pin_tenant_account_resolver_execute_acl.sql` and update the release note. The SQL blob is unchanged (`ee0350b05cfdbf005be4fcbdb2e9eeeae4ffab53`). #312 is Draft/open and exact-head CI is running.

### Post-merge dependency synchronization still required

- PR #298–#309 have had candidate duplicate migration paths removed. Their branches now need the canonical Staging migration files and their contract tests/docs need to reference the applied versioned filenames. This must be done without reintroducing migration additions in their diffs after retargeting to Staging.
- #308's exact-head quality check before the #311 merge failed because its contract test expected canonical `20261215155339` which was absent from its stacked branch. This is expected after centralization and must be resolved by synchronizing branch trees from the merged Staging base.
- #304 is superseded by #307; #297 is superseded by #311. Close only after their parent/canonical PR merges are complete and their unique changes remain in Staging.

### Post-merge branch synchronization — canonical migration tree propagated

After #311/#312 merged to Staging, the exact 12 canonical migration blobs from Staging were added to the dependent PR branch trees via normal fast-forward commits (no force push). This prevents each stacked PR from deleting or reintroducing the source files when its base is retargeted to Staging. Branch heads after sync:
- #295 `4d84d988371bea92d9ae2848a6ff870733ba9a91`
- #296 `64eced283b4d872789cb58ceef472266480d118b`
- #298 `8453c97702b23e33536a798c946ea8cee0677f3e`
- #299 `988579751dbb10c084d230afd42b9fe0cf15736d`
- #300 `aeae3eb832d6b8634a74d70e862e7a3fe9b0c12f`
- #301 `1d78a65bc653abf1101ffc392a966c83920c5b44`
- #302 `0ce40fa8788391e0994c1e79448af362aa881cac`
- #303 `e78094336d6d014eab9b1fab2b48d7b26ddb7bb9`
- #305 `d5861e74d27433d76e999a1f818140f7f4807834`
- #307 `a51525452e80c7463861e3d891cdefd2571d9140`
- #308 `d276978d129b5cf37fde4c0a719cf2835c511f46`
- #309 `b0e6ec076fa00d710faef10de84f7e9b908af15`

Updated dependent test source references to canonical Staging versions: UOM `55329`, bin transfer `55331`, replenishment `55334`, Finished Goods bridge `55336`, Kitchen ticket link `55341`, Procurement requisition `55339`. Updated Procurement pgTAP fixture across the domain stack to include explicit tenant catalog mapping and server-controlled Platform Owner claims, avoiding the previously measured 40/62 early-stop failure.

### Exact-head CI after synchronization

- #295/#296/#298–#309 are running fresh exact-head workflows; do not use prior-head PASS/FAIL for merge decisions.
- #300's earlier CRM replay failure was the same missing tenant catalog mapping in `procurement_purchase_order_approval.test.sql`; the complete #311 fixture correction is now copied across the stack. Fresh exact-head CI is pending.
- #308's prior missing-file ENOENT is addressed by adding canonical migration source files to both #307 and #308 branch trees. Fresh exact-head CI is required.
- #311 merged at `9ee9ac5ae36f47ae41052cc6eecfda2ec699b70e`; #312 merged at `184ecd08398389ce10d86e543112f880994a7752`.
- Staging migration history now has all 12 canonical source identities: 11 pre-existing applied migrations plus resolver ACL migration version `20261215190335`. Read-only ACL remains anon=false, authenticated=true, service_role=false.

### Canonical domain branch consolidation progress

- PR #299 (Inventory Operations Edge API), #300 (UOM conversion approval), #301 (bin transfer lifecycle) and #302 (replenishment request) have been merged into the canonical Inventory branch of PR #298 using merge commits. Their unique API/Edge/test changes are preserved in #298's head; the sub-PRs are closed as merged into the canonical Inventory branch, not directly into Staging.
- PR #296 (Menu/Recipe Owner ACL, CORS origin reconciliation and security migration source restoration) has been merged into the canonical Menu/Recipe branch of PR #286. #286 now contains the unique Owner ACL/CORS changes plus the two already-applied security migration sources `20261212190957` and `20261212191158`.
- PR #297 was closed as superseded after its unique release note, ACL migration and pgTAP conversions were ported to merged PR #311/#312.
- #298 is the canonical Inventory PR to Staging and now includes #299–#302. #286 is the canonical Menu/Recipe PR and now includes #296. #303 remains the next Inventory sub-PR; #305 is the Kitchen domain candidate; #307 is the Procurement domain candidate.
- #303/#305/#307 quality failures from stale contract paths were corrected by referencing canonical Staging migration versions. The procurement runtime fixture was made idempotent with `on_conflict=tenant_id,inventory_item_id` and `Prefer: resolution=merge-duplicates` to tolerate existing test mappings in disposable replay. Fresh exact-head runs are in progress.

### Disposable runtime probe socket failure — safe retry/reconciliation correction

#286's migration replay completed migration and pgTAP stages, then the local procurement runtime probe received a transient `UND_ERR_SOCKET` / `TypeError: fetch failed` from the disposable local API gateway. This is a gateway transport failure, not a SQL or authorization assertion failure. The test harness previously let the rejected fetch escape before its existing state-reconciliation logic could run.

Updated the shared local runtime harness in the canonical Inventory branch and propagated it to #295/#286/#299–#309:
- Convert transient local gateway socket closure into explicit ambiguous HTTP 503.
- Retry read-only GETs with bounded backoff.
- Retry only explicit idempotent upsert fixture POSTs (tenant catalog) with the same conflict key.
- Existing mutation probes still reconcile authoritative database state before retry; arbitrary non-idempotent mutations are not blindly retried.
- No production application behavior or RLS/ACL policy was changed.

Latest source commit on canonical Inventory branch: `a8684997b2d51311d4bec2e67144ed18fea4da8e`. Fresh exact-head CI is required for all branches after this harness change.

## Additional implementation and reconciliation checkpoint — 16 Dec 2026

### Merged provenance PRs

- #311 — merged to Staging at `9ee9ac5ae36f47ae41052cc6eecfda2ec699b70e`: canonical 11 applied Inventory/Kitchen/Procurement sources and resolver ACL source pin.
- #312 — merged at `184ecd08398389ce10d86e543112f880994a7752`: source filename normalized to the actual applied database version `20261215190335`; SQL blob unchanged.
- #313 — merged at `82df228edf1f69afde12725f72e2952667f37b29`: restored five Procurement/AP migration source files for already-applied versions `20261212063325`, `20261212063328`, `20261212063330`, `20261212063335`, `20261212070155`; includes five pgTAP files and exact-head replay. No reapplication of these historical migrations.

### Clean Inventory domain port

- Created PR #314 from the current Staging head `82df228edf1f69afde12725f72e2952667f37b29` to avoid the 79-commit-behind legacy #298 branch and its duplicate migration diffs.
- Ported 15 unique non-migration files from the #298–#302 stack: Inventory Operations Edge API, five release notes, six pgTAP contracts, two Node lifecycle contracts, and three quality-check steps.
- No migration files are added in #314. The migration sources are inherited from current Staging via #311/#312.
- Exact head `ee213823d4f207468b0b65b3b54000bd16549f00`: quality checks SUCCESS; Feature acceptance/Midtrans SUCCESS; CRM disposable replay and local migration replay IN_PROGRESS at last poll. Finance provisioning contract SUCCESS; actual provisioning step SKIPPED by design. Merge is blocked until both replay jobs complete successfully.
- Legacy #299/#300/#301/#302 are stacked on #298 and their compare-to-#298 unique changes are limited to the shared procurement tenant-isolation runtime fixture; #302's two-line replenishment contract change is already byte-identical to the source port in #314. The tenant-isolation fixture change is being ported to the Procurement owner PR, not duplicated in Inventory.
- #304 is superseded by #307 after content comparison; #297 is superseded by #311. Do not close until the replacement PRs are merged and unique file inventory verified.

## Canonical clean-domain PRs and supersession map — 16 Dec 2026

The 18-domain consolidation now uses clean Staging-based branches for the active implementation stack. Legacy stacked PRs remain open until their replacements merge and the full unique-file diff is reconciled.

| Canonical domain PR | Domain | Source PRs absorbed | Current status |
|---|---|---|---|
| #314 | Inventory & Warehouse | #298, unique portions of #299–#302 | **Merged** to Staging at `b705ab33c3c0b4e2e2b8a0579cf84486512451df`; exact-head quality, CRM/HR replay and disposable migration replay PASS. |
| #317 | Kitchen & Production | #303, #305; Finished Goods/KDS unique files | Open, clean Staging-based PR; quality, CRM/HR, KDS, CORS, requisition/receiving contracts and Feature/Midtrans PASS; disposable migration replay pending at last poll. |
| #318 | Procurement & Supplier | #307–#309; requisition, invoice proof, receiving and QA-only technical workflow | Open, stacked on #317; no migration files; retarget to Staging after #317 merges and rerun exact-head CI. |
| #311–#313 | Migration & Reconciliation | Migration source provenance | **Merged**; see above for commits and source versions. |

### Legacy stack disposition

- #298 is superseded by #314. The canonical Inventory Operations Edge API, release docs, six pgTAP contracts, two Node contracts and CI steps were ported to #314. No migration is re-added.
- #299–#302 do not retain distinct Edge API implementations beyond #298; their shared tenant-isolation runtime fixture is carried with Procurement. The two-line replenishment contract delta is byte-identical to the contract in #314. Close only after #314/#318 merged and file-level verification confirms no unique change remains.
- #303/#305 are superseded by #317. Finished Goods bridge, POS Finished Goods boundary, Kitchen ticket-batch link, dlice-orders authorization helper and CORS/action probe updates were ported. Inventory Operations Edge API is owned by #314, not duplicated in #317.
- #304 is superseded by #307/#318 after comparison: the unique requisition release note, PO approval pgTAP, requisition-scope pgTAP and Node contract are byte-identical to the canonical procurement branch; #307/#318 additionally retain the Kitchen workflow contract and explicit owner-approved tenant catalog fixture. Close after #318 merges.
- #307–#309 are superseded by #318. The final dlice-orders Edge Function, invoice proof verifier, tenant-scoped requisition and receiving contracts, read-only P01–P15 workflow, guarded positive E2E and runtime fixtures are carried in #318. All migration source files are already on Staging through #311–#313 and are excluded from #318.
- #297 is superseded by #311; close only after #311 is merged (completed).

### Exact-head CI and test-count discipline

- #314 exact head `018ebf967026233e7b703121a2d5bde7d08649ef`: quality PASS, CRM/HR replay PASS, disposable migration replay PASS, Feature/Midtrans PASS. Merged.
- #317 exact head `99bef2518c7c2bd6befa539fb2f251d9cf7116f1`: quality PASS, CRM/HR replay PASS, stock-transfer same-tenant boundary PASS, Staging CORS probes PASS, procurement receiving/requisition contracts PASS, Kitchen KDS PASS, Feature/Midtrans PASS; migration replay was IN_PROGRESS at the last poll. QA Finance provisioning contract passed; actual provisioning job is manual-only/skipped on PR.
- #318 exact-head CI is pending because it is stacked on #317. It must be retargeted to `staging` and fully rerun after #317 merges.
- Never count a workflow as PASS from an earlier head. No job may be skipped/blocked when it is a required gate; the QA account provisioning step is a separate manual operational action, not a required PR contract job.

### Issue routing / ownership

- #34 — master 18-domain progress, 51-PR inventory and consolidation status.
- #170 — migration source provenance, duplicate migration families and Staging migration history reconciliation.
- #45 — authenticated runtime E2E and E6 acceptance, including order-to-cash and production-to-Finished-Goods ledger reconciliation.
- Domain implementation ownership follows the canonical PRs above; legacy PRs are tracked as superseded dependencies until the clean replacements merge. No independent GitHub assignee is asserted unless an assignee is explicitly returned by GitHub.

### Latest post-merge stack state

- #317 Kitchen & Production merged to Staging at `424aacff9f5e9ea366e8ecb15f4bec534c0ae788`. Exact head `99bef2518c7c2bd6befa539fb2f251d9cf7116f1` passed quality, CRM/HR disposable replay, disposable migration replay, stock-transfer same-tenant boundary, CORS runtime probes, Procurement receiving/requisition contracts, KDS offline contracts and Feature/Midtrans.
- #318 Procurement & Supplier is now retargeted to `staging` after #317 merged. It contains no migration paths. Latest head `c985b87af5b78a82843deb006188cf3438e0f4d8`; exact-head quality and replay workflows have been triggered and are pending/running. Initial quality failure on the previous head was fixed: the local invoice runtime fixture now uses neutral Primary/Foreign tenant labels, and the procurement contract now reads the canonical applied migration filenames restored by #313.
- Legacy #315 and #316 are now superseded by #317 and #318 respectively. Keep them open until #318 passes and final unique-file reconciliation is complete; then close as superseded.

### Menu & Recipe status correction

- PR #286 is already merged to Staging (Menu/Recipe Owner catalog adapter, owner ACL and CORS reconciliation). It is a completed Menu & Recipe domain candidate, not an outstanding open PR.
- The Menu & Recipe adapter source and owner ACL tests were ported in #286; its inherited migration files are now canonical via #311/#312. No migration should be re-added by a later domain PR.


## Verified refresh — 2026-12-16 (post-Inventory/Kitchen/Procurement merges)

Observation target: Supabase staging project `higoadrzxnhzbbwhdbmh`, healthy PostgreSQL 17.11; Git branch `staging` HEAD `7cf4d5fcdba990d1aea8d3d984037bc827e5fb1c`.

- Live Supabase migration history: **157 applied versions**.
- Staging Git tree at the observed HEAD: **155 migration source files**. All 155 source version prefixes are present in applied history; there are no source-only unapplied versions and no duplicate source version prefixes.
- Two applied versions have no matching source filename in the staging tree: `20261212164649` (recorded name `20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc`) and `20261212192430` (`canonical_tenant_display_names`). Exact source files were recovered from the governance branch and are included in this PR as source-only provenance restoration. Their recorded database versions are already applied; do not reapply them or edit `schema_migrations`.
- The recovered source blobs are `6248b674eb90fe8abb0d5e3e208fb3d715804684` and `f40dbbe4734277e8b15d5caa4b75c74c98d07694`, respectively. Disposable replay must pass with these files present before this source-parity repair is accepted.
- Current Staging merges verified: #314 Inventory & Warehouse, #317 Kitchen & Production, and #318 Procurement & Supplier (in addition to earlier #311–#313 source provenance and #286 Menu/Recipe). PR #315/#316 are closed unmerged and must be treated as superseded, not merged.
- Existing governance PR #289 is stale relative to this staging HEAD: 113 commits ahead / 146 behind, 48 changed paths, mergeable=false. Its exact head had Free quality PASS but fixture-cleanup FAIL; its Vercel checks failed. A clean staging-based port is being prepared rather than merging this divergent branch.
- On the observed Staging HEAD, disposable migration replay, Free quality, Procurement receiving contract, CORS runtime, stock-transfer boundary, browser smoke, Feature/Midtrans and Kitchen KDS checks passed. Free quality also has a later cancelled run; staging E6 fixture-cleanup failed. These failures are not suppressed or counted as PASS.
- Staging currently contains 32 workflow YAML files. The 18-domain ownership/crosswalk is an inventory target; physical workflow consolidation and complete E6 remain in progress.

This refresh is an evidence snapshot, not a completion declaration. No production mutation, Staging business-data mutation, migration application, or release-gate opening is authorized by this document.


### PR #319 exact-head port and remediation — 16 Dec 2026

- Clean staging-based replacement for stale #289 is PR #319: `reconcile/18-domain-governance-staging-20261216`, base `staging`. It ports 39 unique paths plus reviewed merged workflow/test changes and restores applied migration sources 20261212164649 and 20261212192430.
- At the first exact-head quality run, 873/874 repository contract tests passed. The sole failure was `tests/contracts/migration-source-recovery-contract.test.mjs`: it expected the disposable replay command `supabase db reset --no-seed`, while the merged current-Staging workflow still used `supabase db reset`. The workflow was corrected in commit `305d745fa9ffc7bf8c498134968b8799a7c63ad6`; the corrected exact-head run is pending and must pass before merge.
- Other completed PR #319 checks at the prior head: Server-only deny policy, KDS, Procurement receiving, Procurement requisition, QA Finance Controller provisioning, backup/restore, Feature/Midtrans, REST direct-client deny, and 150-branch concurrency all PASS. Disposable migration replay and CRM replay were still running at the last snapshot.
- Vercel check on #319 is SUCCESS. This does not replace the application/browser E6 acceptance.
- The failed quality job skipped its downstream dependent steps after the single assertion failure; those are not PASS and must execute on the corrected head.
