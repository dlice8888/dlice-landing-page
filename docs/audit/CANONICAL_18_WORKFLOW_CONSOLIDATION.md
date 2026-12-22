# Canonical 18 workflow consolidation map

Baseline before this PR: Staging HEAD 8f3634bea50ee26ba11cf3e5bf2a877c643c2865; main HEAD 6f9339d2eec5cf1ab4094869c5fda8326e478e67.
Measured workflow YAML count before this PR: 32 on Staging, 19 on main. This PR retires one stale, unsafe migration-history repair workflow on main, yielding 18 on main; Staging remains 32. The table below is a domain-level target map, not yet a complete file/job crosswalk against the current 32 Staging files. No additional workflow may be retired until its triggers, permissions, concurrency rules, secrets/environment gates, artifacts, and job dependencies are mapped and preserved.

| Canonical workflow | Existing Staging workflow files to absorb |
|---|---|
| 01 Executive Command Center | `executive-command-center.yml` |
| 02 POS & Checkout | `pos-checkout.yml`, `staging-cashier-pos-e6.yml` (main), `staging-kds-pos-stock-positive-e2e.yml` |
| 03 Order Management | `feature-acceptance-midtrans.yml`, `reseller-sales-pricing.yml`, `staging-reseller-cookies-order-e2e.yml`, `staging-reseller-sales-order-e2e.yml`, `staging-reseller-price-boundaries.yml` (main) |
| 04 Kitchen & Production | `staging-kitchen-kds-contract.yml`, `staging-kds-pos-stock-positive-e2e.yml` |
| 05 Menu & Recipe | `staging-kds-pos-stock-positive-e2e.yml` |
| 06 Inventory & Warehouse | `stock-transfer-tenant-boundary.yml`, `staging-pos-migration-version-reconciliation.yml` |
| 07 Procurement & Supplier | `procurement-supplier.yml`, `staging-procurement-positive-e2e.yml`, `procurement-requisition-contract.yml` (main), `branch-operations-disposable-replay.yml` (receiving/branch dependency only) |
| 08 Branch Operations | `branch-operations-disposable-replay.yml` |
| 09 Delivery & Fulfillment | No dedicated workflow in the current Staging inventory; add a job to the canonical workflow when its runtime acceptance exists. |
| 10 CRM & Loyalty | `crm-disposable-db.yml` |
| 11 Finance & Accounting | `staging-e6-fixture-cleanup.yml`, `staging-qa-finance-controller-provisioning.yml` |
| 12 HR & Workforce | `staging-hr-onboarding-e2e.yml` |
| 13 Franchise & Expansion | No dedicated workflow in the current Staging inventory; add a job when franchise runtime acceptance exists. |
| 14 BI & Analytics | `executive-command-center.yml` (read-model/reporting contract only) |
| 15 Admin & Access Control | `internal-table-deny-policy-contract.yml`, `staging-owner-auth-repair.yml`, `staging-provision-it-identity.yml`, `staging-cashier-access-acceptance.yml` (main) |
| 16 SaaS Tenant Management | `staging-tenant-isolation-acceptance.yml`, `staging-rest-deny-runtime.yml`, `staging-p0-public.yml`, `staging-pr308-readonly-tenant-acceptance.yml` |
| 17 Integrations & Automation | `feature-acceptance-midtrans.yml`, `staging-runtime-cors-probes.yml`, `staging-scheduled-mutation-gate.yml` |
| 18 Quality, Compliance & Security | `quality-checks.yml`, `disposable-migration-replay.yml`, `disposable-backup-restore-drill.yml`, `staging-migration-reconciliation.yml (read-only replacement)`, `staging-mutation-policy-audit.yml`, `staging-p0-smoke.yml`, `150-branch-concurrency.yml`, `reusable-node-contract.yml`, `reusable-postgres-qa-script.yml`, `staging-pos-migration-version-reconciliation.yml` (cross-domain), `staging-reseller-price-boundaries.yml` (cross-domain), `verify-superpowers.yml` (main) |

## Shared workflows and duplicate candidates

- `reusable-node-contract.yml` and `reusable-postgres-qa-script.yml` are reusable building blocks. Prefer moving their reusable jobs/actions into the canonical Quality workflow or preserving them as reusable workflows called by canonical workflows; do not count called reusable workflows as independently scheduled owner workflows.
- The same Staging filename may be listed under multiple canonical domains only when the workflow contains distinct jobs for each domain. During implementation, split jobs by owner domain and consolidate trigger surfaces; do not duplicate jobs.
- `staging-e6-fixture-cleanup.yml` is destructive to QA fixtures and must retain an explicit staging-only environment gate and confirmation input.
- Owner/Auth repair and IT identity provisioning are privileged mutation workflows; keep them manual, protected, and auditable. Never merge them into an automatically triggered broad workflow.
- Disposable migration replay and backup/restore must remain isolated from shared Staging and Production.
- No workflow is retired until its jobs are present and passing in the canonical destination, with run-history links preserved.

## Completion gate

1. Exactly 18 canonical owner workflows are present on Staging.
2. Every unique existing job and trigger is mapped; no acceptance test is silently dropped.
3. Privileged mutation workflows retain manual dispatch, environment protection, and explicit staging confirmation.
4. Each canonical workflow has least-privilege permissions, concurrency policy, stable artifacts and owner-domain labels.
5. The canonical workflow suite passes on one exact Staging head.
6. A before/after inventory proves all unique jobs and tests were preserved.
