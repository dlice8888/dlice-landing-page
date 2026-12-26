# Master workflow contract ownership crosswalk

Date: 2026-12-27
Master workflow PR: #483
Rule: The files below are **workflow-integration contract adaptations only**. They switch tests from deleted child-workflow paths to the consolidated master workflow or its reusable quality/replay scripts. They do not transfer product implementation, migrations, Edge business logic, or domain feature ownership out of the 18 canonical domain PRs.

| Contract file | Canonical owner | Domain | Workflow-only adaptation |
|---|---:|---|---|
| `tests/contracts/branch-checklist-audit-contract.test.mjs` | #487 | 08 Branch Operations | Checks the master disposable replay job and script. |
| `tests/contracts/cross-module-negative-acceptance-contract.test.mjs` | #306 | 18 Quality / Security | Keeps cross-module negative acceptance under the master tenant job. |
| `tests/contracts/default-function-acl-contract.test.mjs` | #306 | 18 Quality / Security | Checks the master disposable replay path and ACL suite. |
| `tests/contracts/historical-cash-backfill-approval-gate-contract.test.mjs` | #474 | 11 Finance | Repoints historical cash gate assertions to master workflow. |
| `tests/contracts/kitchen-kds-offline-contract.test.mjs` | #484 | 04 Kitchen / Production | Checks the master authenticated E6 boundary for KDS. |
| `tests/contracts/master-staging-acceptance-summary.test.mjs` | #483 | Workflow orchestration | Tests the consolidated acceptance status classifier itself. |
| `tests/contracts/migration-source-recovery-contract.test.mjs` | #306 | 18 Quality / Security | Checks canonical fixture injection in master replay and the replay script. |
| `tests/contracts/no-legacy-staging-fixture-automation.test.mjs` | #306 | 18 Quality / Security | Checks retired fixture automation and master-only protected acceptance. |
| `tests/contracts/owner-reseller-staging-workflows.test.mjs` | #452 | 02 POS / Checkout | Repoints Owner/reseller acceptance to the master workflow. |
| `tests/contracts/pos-checkout-workflow-contract.test.mjs` | #452 | 02 POS / Checkout | Checks separate Cashier access and POS E6 master jobs. |
| `tests/contracts/procurement-supplier-invoice-intake-contract.test.mjs` | #279 | 07 Procurement / Supplier | Checks the consolidated disposable Edge runtime script. |
| `tests/contracts/procurement-supplier-workflow-contract.test.mjs` | #279 | 07 Procurement / Supplier | Repoints Procurement acceptance to master jobs. |
| `tests/contracts/reseller-authenticated-order-e2e.test.mjs` | #284 | 03 Order Management | Checks the master authenticated reseller order gate. |
| `tests/contracts/reseller-cookies-order-acceptance.test.mjs` | #284 | 03 Order Management | Checks Cookies reseller order job in master workflow. |
| `tests/contracts/reseller-e6-stable-fixture-contract.test.mjs` | #306 | 18 Quality / Security | Checks the consolidated authenticated E6 prerequisite chain. |
| `tests/contracts/reseller-permission-provisioning-contract.test.mjs` | #306 | 18 Quality / Security | Checks the protected reseller permission fixture job. |
| `tests/contracts/reseller-sales-workflow-consolidation.test.mjs` | #284 | 03 Order Management | Checks consolidated reseller job names and independent confirmation inputs. |
| `tests/contracts/staging-cashier-pos-e6-workflow-contract.test.mjs` | #452 | 02 POS / Checkout | Checks Cashier POS E6 as a dedicated manual Staging job. |
| `tests/contracts/staging-cors-origin-allowlist.test.mjs` | #306 | 18 Quality / Security | Replaces child CORS workflow assertions with the master CORS job. |
| `tests/contracts/staging-hr-onboarding-e2e-contract.test.mjs` | #488 | 12 HR / Workforce | Checks HR onboarding as an E6 subflow in master workflow. |
| `tests/contracts/staging-it-identity-provisioning-contract.test.mjs` | #306 | 18 Quality / Security | Checks IT identity provisioning in master workflow. |
| `tests/contracts/staging-migration-reconciliation-contract.test.mjs` | #306 | 18 Quality / Security | Replaces hard-coded migration totals with dynamic source/remote fail-closed reconciliation. |
| `tests/contracts/staging-owner-auth-admin-script.test.mjs` | #490 | 15 Admin / Access Control | Checks Owner Auth repair job and confirmation boundary in master. |
| `tests/contracts/staging-passwordless-e2e-contract.test.mjs` | #306 | 18 Quality / Security | Checks passwordless role probes and manually gated positive-path jobs. |
| `tests/contracts/staging-scheduled-mutation-gate.test.mjs` | #306 | 18 Quality / Security | Checks all positive Staging writes remain explicit/manual and separate. |
| `tests/contracts/staging-secret-workflow-contract.test.mjs` | #306 | 18 Quality / Security | Checks protected master tenant-isolation job and six role identities. |
| `tests/contracts/staging-tenant-gate-deploy-acceptance-contract.test.mjs` | #306 | 18 Quality / Security | Checks tenant gate and mutation policy through master job boundaries. |
| `tests/contracts/stock-workflow-rpc-acl-contract.test.mjs` | #469 | 06 Inventory / Warehouse | Checks stock RPC ACL contract is included in the master quality suite. |
| `tests/contracts/tenant-cashier-access.test.mjs` | #452 | 02 POS / Checkout | Repoints cashier access contract to master workflow. |
| `tests/contracts/tenant-recipe-bom-edge.test.mjs` | #485 | 05 Menu / Recipe | Removes the deleted replay-workflow dependency; schema and Edge assertions remain. |
| `tests/contracts/tenant-release-gate-contract.test.mjs` | #306 | 18 Quality / Security | Adds branch-scoped authorization assertions before release-gate exemptions. |
| `tests/contracts/tenant-runtime-probe-contract.test.mjs` | #306 | 18 Quality / Security | Repoints protected P01–P15 assertions to the master job. |
| `tests/contracts/tenant-worker-profile-role-contract.test.mjs` | #488 | 12 HR / Workforce | Checks the worker-role contract is included by the master quality-suite action. |

## Ownership and merge rule

- Domain PRs remain the source of truth for their feature code, migrations, SQL tests, runtime probes, and domain-specific acceptance.
- PR #483 owns only the single workflow, reusable GitHub Actions, workflow orchestration scripts, and the compatibility changes required because the child workflow YAML files no longer exist.
- The crosswalk above records the domain owner of each compatibility contract; it is not a 19th business domain.
- The master workflow must not be integrated until all domain PR patches required by its contracts are present on the same candidate SHA and the exact-head disposable suite passes.
- No hosted migration, production mutation, release-gate opening, or protected Staging probe is implied by this PR.
