# FnB OS GitHub governance consolidation — 32 Staging workflows → 18 domains

Date: 2026-12-22
Repository: `dlice8888/dlice-landing-page`
Observed Staging HEAD: `59fb6ebe336f2f2653fabede8540bed5449f84f4`

## Target and current measured state

| Object | Current | Target | Disposition |
|---|---:|---:|---|
| Open implementation issues | 18 | ≤18 | Achieved: exactly #322–#339 |
| Open PRs | 37 | ≤18 | Not achieved; bulk snapshots and superseded OIDC drafts closed; 19 excess remain |
| Staging workflow YAML files | 32 | ≤18 | Not achieved; main is now 18; Staging still needs job-by-job consolidation |

Main workflow YAML count is exactly 18 after PR #447. Staging workflow YAML count remains 32. PR #445 and #450 are merged to Staging; PR #447 is merged to main. PRs #111, #117, #246, #361, #448 and #449 are closed with source branches preserved. Historic merged/closed PRs remain visible as audit records. The target concerns active work and executable workflow definitions, not deletion of history.

## Canonical issue ownership (one per domain)

| # | Domain | Canonical issue |
|---:|---|---:|
| 01 | Executive Command Center | #322 |
| 02 | POS & Checkout | #323 |
| 03 | Order Management | #324 |
| 04 | Kitchen & Production | #325 |
| 05 | Menu & Recipe | #326 |
| 06 | Inventory & Warehouse | #327 |
| 07 | Procurement & Supplier | #328 |
| 08 | Branch Operations | #329 |
| 09 | Delivery & Fulfillment | #330 |
| 10 | CRM & Loyalty | #331 |
| 11 | Finance & Accounting | #332 |
| 12 | HR & Workforce | #333 |
| 13 | Franchise & Expansion | #334 |
| 14 | BI & Analytics | #335 |
| 15 | Admin & Access Control | #336 |
| 16 | SaaS Tenant Management | #337 |
| 17 | Integrations & Automation | #338 |
| 18 | Quality / Compliance / Security | #339 |

Shared migration provenance, CI policy, Auth preflight and E2E acceptance governance are consolidated into #339. Former shared trackers #34, #45 and #170 were closed administratively after their active responsibilities and links were transferred to #339; their historical bodies/comments remain available. This does not close any technical acceptance criterion.

## Canonical workflow ownership map

The target is exactly one workflow owner file per business domain. A canonical workflow can contain multiple jobs and contract/runtime checks. Manual Staging mutations remain manually dispatched with explicit boolean confirmation and protected Environment guards. The mapping is based on current workflow names and their actual purpose.

| Domain | Canonical target workflow | Current workflow files routed to it |
|---:|---|---|
| 01 Executive Command Center | `.github/workflows/executive-command-center.yml` | `owner-command-center-contract.yml`; `owner-command-center-runtime-acceptance.yml` |
| 02 POS & Checkout | `.github/workflows/pos-checkout.yml` | `staging-cashier-access-acceptance.yml`; `staging-cashier-pos-e6.yml` |
| 03 Order Management | `.github/workflows/order-management.yml` | `reseller-e6-staging.yml`; `reseller-pricelist-contracts.yml`; `staging-reseller-price-boundaries.yml`; `staging-reseller-sales-order-e2e.yml`; `staging-reseller-cookies-order-e2e.yml` |
| 04 Kitchen & Production | `.github/workflows/kitchen-production.yml` | `staging-kitchen-kds-contract.yml`; `staging-kds-pos-stock-positive-e2e.yml` |
| 05 Menu & Recipe | `.github/workflows/menu-recipe.yml` | `staging-owner-reseller-pricelist-import.yml` (Owner catalog/pricing acceptance; menu/recipe contracts also run in domain contract suite) |
| 06 Inventory & Warehouse | `.github/workflows/inventory-warehouse.yml` | `stock-transfer-tenant-boundary.yml` |
| 07 Procurement & Supplier | `.github/workflows/procurement-supplier.yml` | `procurement-receiving-contract.yml`; `procurement-requisition-contract.yml`; `staging-procurement-positive-e2e.yml` |
| 08 Branch Operations | `.github/workflows/branch-operations.yml` | `branch-operations-disposable-replay.yml`; `150-branch-concurrency.yml` |
| 09 Delivery & Fulfillment | `.github/workflows/delivery-fulfillment.yml` | No dedicated workflow file today; add domain contract/runtime jobs from the existing delivery contract suite before declaring this workflow complete. |
| 10 CRM & Loyalty | `.github/workflows/crm-loyalty.yml` | `crm-disposable-db.yml` |
| 11 Finance & Accounting | `.github/workflows/finance-accounting.yml` | `staging-qa-finance-controller-provisioning.yml` |
| 12 HR & Workforce | `.github/workflows/hr-workforce.yml` | `staging-hr-onboarding-e2e.yml` |
| 13 Franchise & Expansion | `.github/workflows/franchise-expansion.yml` | No dedicated workflow file today; add the franchise opening-gate contract suite before declaring this workflow complete. |
| 14 BI & Analytics | `.github/workflows/bi-analytics.yml` | No dedicated workflow file today; add BI ingestion/lineage/freshness contract jobs before declaring this workflow complete. |
| 15 Admin & Access Control | `.github/workflows/admin-access-control.yml` | `internal-table-deny-policy-contract.yml`; `staging-owner-auth-repair.yml`; `staging-provision-it-identity.yml`; `staging-rest-deny-runtime.yml` |
| 16 SaaS Tenant Management | `.github/workflows/saas-tenant-management.yml` | `staging-tenant-isolation-acceptance.yml`; `staging-pr308-readonly-tenant-acceptance.yml`; `staging-p0-public.yml`; `staging-p0-smoke.yml` |
| 17 Integrations & Automation | `.github/workflows/integrations-automation.yml` | `feature-acceptance-midtrans.yml`; `staging-runtime-cors-probes.yml` |
| 18 Quality / Compliance / Security | `.github/workflows/quality-compliance-security.yml` | `quality-checks.yml`; `disposable-backup-restore-drill.yml`; `disposable-migration-replay.yml`; `staging-e6-fixture-cleanup.yml`; `staging-migration-history-repair.yml`; `staging-mutation-policy-audit.yml`; `staging-pos-migration-version-reconciliation.yml`; `staging-scheduled-mutation-gate.yml`; `reusable-node-contract.yml`; `reusable-postgres-qa-script.yml` |

The current inventory is 41 files. The map accounts for all 41: 2 + 2 + 5 + 2 + 1 + 1 + 3 + 2 + 0 + 1 + 1 + 1 + 0 + 0 + 4 + 4 + 2 + 10 = 41.

## Workflow migration acceptance (must pass before deleting any source workflow)

For every source workflow:
1. Preserve event triggers, branch/path filters, workflow_dispatch inputs, permissions, environments, secrets, concurrency settings, timeouts, artifacts, job IDs where required, and protected mutation gates.
2. Port each unique job and assertion into the canonical domain workflow. A shared check must execute from the owning domain workflow; do not silently remove coverage.
3. Preserve stable required-check names or update branch protection only after proving all PR callers and protections have migrated.
4. Run each canonical workflow on an exact Staging commit and relevant PR paths. Require all mandatory jobs to execute; SKIPPED/BLOCKED is not PASS.
5. Compare source and target workflow job/step matrices and retain the before/after manifest in the PR.
6. Only then delete superseded source workflow files. Never delete a manual-only mutation/cleanup workflow until its replacement is verified with the same guards.

The two reusable workflow files are not exempt from the 18-file cap. Their job logic must be inlined into domain workflow files or converted to repository-local composite actions outside `.github/workflows/` before deleting the reusable workflow files.

## PR consolidation policy

- One active canonical PR at most per domain; domain PRs contain implementation, migrations, contracts, runtime acceptance and reconciliation for that domain.
- Do not open separate PRs for a test, migration, documentation or workflow that belongs to an existing domain.
- Cross-domain dependencies are recorded as linked issue/PR dependencies; every changed file and migration has exactly one primary owning domain.
- Do not close an open PR until its unique changed files, commits, migration versions, tests and workflow logic are proven merged or ported into the canonical owner PR.
- Do not merge a giant Staging→main promotion envelope as a substitute for domain PR review. Keep PR #246 as the single promotion envelope; do not open duplicate main-based promotion PRs.
- Do not force-push, mass-close, mass-merge, or apply Staging migrations as part of this governance-only inventory.

## PRs closed as proven duplicates during this pass

- #424 closed unmerged; its four Cookies import files are included in merged PR #426 (which additionally contains Owner UI and test coverage).
- #425 closed unmerged; its head commit `c88fd1810d1c0f7cd20b7c4c52d3496cb65c3962` is an ancestor of current Staging HEAD `e6bb37e6e67284a10ef9e1ae8ad4ff20cc8171ee` (0 commits ahead, 21 behind). PR #246 remains the only Staging→main promotion envelope.
- #434 closed unmerged; its ledger blob SHA `856aeec5090eedc21f7d2dc0251a7431da276ca2` is identical to the current Staging blob. PR #246 remains the only Staging→main promotion envelope.

Other active PRs remain open pending exact file/commit/migration provenance review. The 18-PR limit is not yet achieved.

## Current measured result

- Canonical issues: **18/18 open** (#322–#339).
- Active PRs: **45/≤18 target** after closing three proven duplicates; still over target.
- Workflow YAML files on Staging: **41/≤18 target**; no workflow file has been deleted in this governance pass.
- No database migration, production resource, Staging business data or release gate was changed by this consolidation inventory.


## Live execution addendum — 22 Dec 2026

The 41-file table above is the historical pre-consolidation baseline. Domain 01 has since been physically consolidated:

- PR #435 added `.github/workflows/executive-command-center.yml` and passed exact-head contract/static/evidence checks plus the protected Staging Owner-only runtime acceptance.
- PR #436 removed the two superseded Owner Command Center source workflow files after the replacement passed.
- Cleanup merge: `c4c844ae8d41fc62aac843fcf97c33a4eae83d7e`.
- Latest live measurement from GitHub API (22 Dec 2026, after additional workflow/PR activity): Staging branch HEAD `8f3634bea50ee26ba11cf3e5bf2a877c643c2865`; Staging workflow YAML files **32**; main workflow YAML files **19**; open PRs **41**; open issues remain the canonical **18** (#322–#339).
- Counts are measured from the branch trees and open-PR search, not inferred from this historical mapping table. The main branch is currently one workflow over the 18-file target; Staging is 14 over; active PRs are 23 over.
- No workflow files or open PRs were mass-deleted as part of this update. The 18-domain ownership map is not yet a physically completed consolidation.

This is a domain-level workflow consolidation result only. It does not certify Executive business E6 or the other 17 workflow domains. Continue to preserve source workflow files until each canonical replacement has passed its own acceptance gates. Production remains audit-only; tenant/public routing release flags remain false.
