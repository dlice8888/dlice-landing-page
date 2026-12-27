# D'Lice 45-to-18 Domain PR Port Ledger

Updated: 2026-12-27
Repository: `dlice8888/dlice-landing-page`
Staging baseline used for clean domain branches: `85ff1fa1006483306746911fd4c22f1d052fa5df`

## Canonical 18-domain ownership

| Domain | Issue | Canonical PR | Ported scope / current disposition |
|---|---:|---:|---|
| 01 Executive Command Center | #322 | #373 | Executive approval center, owner adapters, migration `20261129104739`; ERP shell overlap still needs final UI/file ownership reconciliation. |
| 02 POS & Checkout | #323 | #452 | POS cart/shift/tender/refund/receipt, HQ manual payment safety and cash-only policy. POS owns active migrations `20261129180000`, `20261130121101` and `20261130121103`. DLC-HQ daily SKU capacity is Domain 08 #487; Owner branch-assignment hardening `20261130121102` and the shared Edge router are Domain 18 #306. |
| 03 Order Management | #324 | #284 | Order state, routing, queue, notification, cancellation, refund and timeline modules/migrations/contracts. |
| 04 Kitchen & Production | #325 | #484 | KDS lifecycle, prep SLA/station board, production planner and consumption reconciliation. Depends on POS payment-to-KDS dispatch. |
| 05 Menu & Recipe | #326 | #485 | BOM, recipe change/version, costing, stock availability and Owner-controlled catalog publication. |
| 06 Inventory & Warehouse | #327 | #469 | Tenant catalog mapping, stock balances, adjustments, cycle count, replenishment, UOM, stock movement and warehouse location. PR #287 remains source overlap. |
| 07 Procurement & Supplier | #328 | #279 | PO approval dependency, supplier invoice, three-way AP, settlement and stock reconciliation. Older PO migration was not duplicated because Staging already has equivalent approved version `20261206063012`. |
| 08 Branch Operations | #329 | #487 | Branch-scoped product availability policy plus DLC-HQ shared daily SKU capacity migration `20261222144721`, SQL tests, and 100-unit combined POS/online SKU concurrency preflight. Broader branch operations E2E remains a gap/dependency. |
| 09 Delivery & Fulfillment | #330 | #478 | Reseller POD private proof and branch revenue recognition; stacked on Finance PR #474. |
| 10 CRM & Loyalty | #331 | #486 | Tenant-scoped customer segmentation, atomic migration and contracts. |
| 11 Finance & Accounting | #332 | #474 | Reseller payment lifecycle, settlement/Finance migration, ACL and local runtime reconciliation. Delivery depends on this PR. |
| 12 HR & Workforce | #333 | #488 | Payroll clearing adapter and role contracts. Deployable HR payroll migration/RPC is still missing; PARTIAL/GAP. |
| 13 Franchise & Expansion | #334 | #491 | Explicit GAP / NOT BUILT contract. No commercial terms or tenant provisioning behavior invented. |
| 14 BI & Analytics | #335 | #489 | Executive sales monitor, finance reporting adapter and contracts split from Domain 01. |
| 15 Admin & Access Control | #336 | #490 | Separate Landing/Login/ERP surfaces, Indonesian business language, 17-position workspace preview and permission matrix. Server-side ACL remains Domain 18. |
| 16 SaaS Tenant Management | #337 | #321 | GitHub OIDC machine-session broker and tenant audit migration. Shared P01–P15 orchestration delegated to Domain 18/master workflow. |
| 17 Integrations & Automation | #338 | #455 | Midtrans verified historical webhook, provider signature validation, integration secret redaction and simulation contracts. Shared `dlice-orders/index.ts` remains single-owned by Domain 18 #306. |
| 18 Quality / Compliance / Security | #339 | #306 | P01–P15 read-only probes, tenant permission resolver, shared `dlice-orders/index.ts` router, Owner branch-assignment migration `20261130121102`, global ACL/search_path contracts, release gates and security acceptance. |

**Workflow is not a 19th domain PR:** clean workflow-only integration is PR #483. It deletes the 32 legacy workflow YAML files and adds one master workflow plus its CI support and contract updates.

## Dependency order

1. SaaS Tenant Management (#321) and Admin & Access Control (#490) establish identity/workspace boundaries.
2. Menu & Recipe (#485) → Kitchen & Production (#484).
3. Inventory & Warehouse (#469) → Procurement & Supplier (#279).
4. POS & Checkout (#452) → Order Management (#284) → CRM & Loyalty (#486).
5. POS/Finance (#452, #474) → Delivery & Fulfillment (#478).
6. Finance (#474) and Integrations (#455) → Admin UI integration display (#490).
7. Quality/Security (#306) and the master workflow (#483) gate all protected acceptance.
8. Franchise (#491) remains blocked until Owner/legal/Finance policy is approved; BI (#489) consumes reconciled operational and Finance sources.

## Migration and provenance reconciliation

- The combined QA candidate `7ee55233160a8adfd414e5b0c9974a3dd9be1d15` passed local disposable replay with 182 unique repository migration versions; the disposable runner injected one temporary canonical tenant fixture migration, hence 183 replay files. This is a historical exact-SHA result, not the final canonical migration inventory.
- That candidate passed 75 pgTAP files / 2,761 assertions, POS capacity concurrency (100/100, one contender committed), reseller payment → Finance settlement/receipt/journal runtime, Branch Operations/CRM replay, 150-branch concurrency and PostgreSQL 17 backup/restore.
- POS PR #452 owns three source-only migrations: atomic receipt persistence `20261129180000`, HQ manual-payment/Midtrans legacy disposition `20261130121101`, and single atomic cash tender finalization `20261130121103`. Domain 18 PR #306 owns Owner branch-assignment hardening `20261130121102`. The applied `20261129133000` and `20261129171431` source files remain byte-identical to the Staging source baseline.
- Branch Operations PR #487 supplies the missing source file for already-applied remote migration `20261222144721`; Finance #474 adds `20261223160000`; Delivery #478 (stacked on #474) adds `20261224120000`; SaaS Tenant Management #321 adds `20261216005000`.
- The verified union of the six migration-bearing canonical branches (#452, #306, #487, #474, #478, #321) contains **187 unique migration versions**. Current Staging remote history has **180 unique applied versions**. After the #487 capacity source file is included, the seven source-only pending versions are exactly `20261129180000`, `20261130121101`, `20261130121102`, `20261130121103`, `20261216005000`, `20261223160000`, and `20261224120000`; there are no remote-only versions in that canonical union.
- Current Staging base source tree still lacks the #487 capacity file, so its 179-file source inventory is not yet identical to the 180-row remote history. The canonical union resolves that remote-only source gap, but the seven new migrations remain pending. No hosted migration apply/repair has been run.
- Master workflow migration reconciliation is being changed to compute source/remote counts dynamically, require the eleven canonical migration versions, and report source/remote divergence as **BLOCKED** (not a CI failure) until all six are applied and the source/remote sets match. Do not hardcode 182 or claim 182/182.
- No hosted migration apply/repair has been run. The six source-only migrations remain pending until operator approval and successful backup/restore preflight.

## Shared-file ownership and resolved integration

- `supabase/functions/dlice-orders/index.ts` is now single-owned by Domain 18 PR #306. The merged handler preserves Staging routes, removes the standalone POS split-tender route from #452, includes Order/Refund fail-closed lifecycle from #284, six reseller payment/settlement actions from #474, and the Owner-only inventory mapping route from #469. The combined action inventory is 294; the split-tender route is absent.
- `supabase/functions/dlice-orders/tenant-permissions.ts` remains owned by Domain 18; do not duplicate it in Admin/Integration PRs.
- Owner branch-assignment migration `20261130121102` and its byte-identical source archive are now owned by Domain 18 #306, not POS #452.
- PR #287 overlaps the Inventory catalog adapter files with PR #469 but has different blob content; reconcile all unique hunks before closing either source PR.
- PRs #164, #181, #225, #378, #470, #472, #473 and audit/provenance PRs remain source branches. Do not close a source PR until its changed paths, unique hunks, migrations, tests, docs and dependencies are represented in the canonical domain PR and exact-head checks pass.

## Acceptance gates

- One candidate SHA for all disposable replays and contracts.
- Source migration inventory equals remote Staging history, including version IDs and provenance.
- Protected P01–P15 are executed read-only on trusted `staging`, not PR event.
- Authenticated E6 and database reconciliation run on the same SHA.
- Backup/restore preflight and 150-branch concurrency PASS on that same SHA.
- Tenant/public release gates stay closed until all required probes PASS; BLOCKED/SKIPPED is never PASS.
- Production remains unchanged.


## Exact migration reconciliation — verified 2026-12-27

The union of active `supabase/migrations/*.sql` files across the current Staging baseline and the canonical domain branches (#452, #321, #474, #478, #487) contains **187 unique versions**. Supabase Staging remote history contains **180 versions**. Every remote version has a source file (`remote-only = 0)); there are **7 source-only pending versions**:

| Version | Canonical owner | Migration |
|---|---:|---|
| `20261129180000` | #452 POS & Checkout | `pos_atomic_receipt_persistence.sql` |
| `20261130121101` | #452 POS & Checkout | `pos_hq_manual_payment_cross_tenant.sql` |
| `20261130121102` | #306 Quality / Security | `harden_owner_branch_assignment_json_boolean.sql` |
| `20261130121103` | #452 POS & Checkout | `pos_cash_tender_single_atomic_finalize.sql` |
| `20261216005000` | #321 SaaS Tenant Management | `staging_machine_session_issuance_audit.sql` |
| `20261223160000` | #474 Finance & Accounting | `reseller_payment_lifecycle_settlement_finance.sql` |
| `20261224120000` | #478 Delivery & Fulfillment | `reseller_delivery_pod_branch_revenue_recognition.sql` |

The DLC-HQ capacity version `20261222144721` is already in remote Staging history; #487 restores its missing source file. It is not an eighth pending migration.

The earlier `182/182` target was the pre-domain-integration baseline. It is no longer the correct inventory after preserving three POS lifecycle migrations, the Owner branch-assignment hardening migration, and the new SaaS OIDC audit migration. Do not delete or archive those active domain migrations merely to force the historical number. The current release candidate is **187 source / 180 remote / 7 pending / 0 remote-only**. No hosted migration has been applied. The correct next equality target, after migration review and explicit Staging approval, is **187/187**.
