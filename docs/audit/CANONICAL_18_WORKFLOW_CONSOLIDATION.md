# Canonical 18 workflow consolidation inventory

## Verified baseline — 22 Dec 2026

- Staging HEAD: `ff406de61fbe271030641e5dd19ad4b9d0972d60`
- Staging workflow YAML files: **35**
- Main workflow YAML files: **19**
- Canonical owner domains: **18**
- This is an inventory and migration contract. No workflow file is removed or renamed by this document.

A YAML file is a workflow file for GitHub Actions even when it is reusable. Therefore, keeping separate `workflow_call` YAML files does not satisfy a hard limit of 18 YAML workflows. Reusable job logic must move into composite actions/scripts or be folded into one of the 18 owner workflows before the source YAML is retired.

## Canonical owner domains and Staging workflow mapping

| # | Canonical workflow | Current Staging workflow sources | Coverage gaps |
|---:|---|---|---|
| 1 | Executive Command Center | `executive-command-center.yml` | — |
| 2 | POS & Checkout | `pos-checkout.yml`, `staging-kds-pos-stock-positive-e2e.yml` | Main-only POS cashier acceptance must be ported before retirement. |
| 3 | Order Management | `feature-acceptance-midtrans.yml`, `reseller-sales-pricing.yml`, `reseller-e6-staging.yml`, `staging-reseller-cookies-order-e2e.yml`, `staging-reseller-sales-order-e2e.yml` | Preserve buyer checkout/payment and reseller H-2 E2E as distinct jobs. |
| 4 | Kitchen & Production | `staging-kitchen-kds-contract.yml`, `staging-kds-pos-stock-positive-e2e.yml` | — |
| 5 | Menu & Recipe | `staging-kds-pos-stock-positive-e2e.yml` | Recipe/BOM acceptance must remain a distinct job. |
| 6 | Inventory & Warehouse | `stock-transfer-tenant-boundary.yml` | — |
| 7 | Procurement & Supplier | `procurement-supplier.yml`, `staging-procurement-positive-e2e.yml` | Main-only requisition contract must be ported. |
| 8 | Branch Operations | `branch-operations-disposable-replay.yml` | — |
| 9 | Delivery & Fulfillment | No dedicated Staging workflow | Add delivery proof/dispatch E2E before claiming coverage. |
| 10 | CRM & Loyalty | `crm-disposable-db.yml` | — |
| 11 | Finance & Accounting | `staging-e6-fixture-cleanup.yml`, `staging-qa-finance-controller-provisioning.yml` | Cleanup remains manual, gated, and Staging-only. |
| 12 | HR & Workforce | `staging-hr-onboarding-e2e.yml` | — |
| 13 | Franchise & Expansion | No dedicated Staging workflow | Add agreement/application/royalty acceptance before claiming coverage. |
| 14 | BI & Analytics | `executive-command-center.yml` | Preserve data lineage and reconciliation jobs. |
| 15 | Admin & Access Control | `internal-table-deny-policy-contract.yml`, `staging-owner-auth-repair.yml`, `staging-provision-it-identity.yml` | Privileged identity repair/provisioning must remain manual and protected. |
| 16 | SaaS Tenant Management | `staging-tenant-isolation-acceptance.yml`, `staging-rest-deny-runtime.yml`, `staging-p0-public.yml` | Keep P01–P09 and REST denial checks distinct. |
| 17 | Integrations & Automation | `feature-acceptance-midtrans.yml`, `staging-runtime-cors-probes.yml`, `staging-scheduled-mutation-gate.yml` | Keep webhook/CORS and scheduled-mutation authorization checks. |
| 18 | Quality, Compliance & Security | `quality-checks.yml`, `disposable-migration-replay.yml`, `disposable-backup-restore-drill.yml`, `staging-migration-reconciliation.yml`, `staging-mutation-policy-audit.yml`, `staging-p0-smoke.yml`, `staging-pr308-readonly-tenant-acceptance.yml`, `150-branch-concurrency.yml`, `reusable-node-contract.yml`, `reusable-postgres-qa-script.yml` | Merge reusable workflows into composite actions/scripts; retain exact-head replay, backup/restore, P0 and concurrency coverage. |

## Main-only workflow files requiring port or disposition

- `procurement-requisition-contract.yml` → Procurement & Supplier.
- `staging-cashier-access-acceptance.yml` → Admin & Access Control / POS.
- `staging-cashier-pos-e6.yml` → POS & Checkout.
- `staging-migration-history-repair.yml` → Quality, Compliance & Security.
- `staging-owner-reseller-pricelist-import.yml` → Menu & Recipe / Order Management (Owner price policy).
- `staging-pos-migration-version-reconciliation.yml` → Quality, Compliance & Security.
- `staging-reseller-price-boundaries.yml` → Order Management.
- `verify-superpowers.yml` → Quality, Compliance & Security.

These 8 main-only files are not evidence that Staging has those jobs. Their unique acceptance logic must be ported to the canonical owner workflow before the main inventory can be reduced safely.

## Consolidation gates

1. Exactly 18 workflow YAML files remain in both Staging and main.
2. Each source workflow is mapped to one canonical owner workflow; a multi-domain workflow may contain multiple jobs but each job has one accountable owner.
3. Before any deletion, produce a source-to-destination job manifest with trigger, permissions, environment, secrets, concurrency, timeout, artifacts, and test-command parity.
4. Privileged mutations retain manual dispatch, protected Staging environment, explicit confirmation, and fail-closed target validation.
5. Disposable migration replay and backup/restore remain isolated from hosted Staging and Production.
6. Reusable workflows are converted to composite actions/scripts if they would keep the YAML count above 18.
7. Exact-head CI and before/after job-count reconciliation must pass before retiring any source workflow.
8. No PR is closed as duplicate/obsolete until its unique code, migrations, tests, and docs have a verified canonical destination.

## Current disposition

- Staging 35 → target 18: **17 YAML files above target**.
- Main 19 → target 18: **1 YAML file above target**.
- No workflow was deleted in this change; consolidation remains PARTIAL.
