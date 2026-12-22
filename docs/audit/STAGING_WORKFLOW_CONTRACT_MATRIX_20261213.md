# Staging Actions workflow contract inventory — 2026-12-13

Staging baseline: 025072999bc84e23d5fa2509485ab709e45fae9b  
Count: 29 YAML workflows, confirmed from GitHub. All declare contents: read. None currently declare workflow_call. The exact source SHA, trigger set, manual flag, protected environment, secret names, artifact use and concurrency group are recorded below.

| Workflow | Source SHA | Triggers | Manual | Environment | Secret names | Artifact | Concurrency |
|---|---|---|---|---|---|---|---|
| 150-branch-concurrency.yml | 760a62c94e374144ceff418f2b04f3f97d55a630 | push, pull_request, workflow_dispatch | yes | — | — | no | 150-branch-concurrency; cancel=true |
| branch-operations-disposable-replay.yml | 52faad62e5e71d8cd184975d2c0ca7e30ef9b85a | pull_request, workflow_dispatch | yes | — | — | no | fnb-os-disposable; cancel=false |
| crm-disposable-db.yml | e3888e265c486e335e873ccd842a65429b31f188 | push, pull_request, workflow_dispatch | yes | — | — | no | crm-disposable-db; cancel=false |
| disposable-backup-restore-drill.yml | 3c596ef163e0c5cd87778c5179a700674cb39564 | push, pull_request, workflow_dispatch | yes | — | — | no | backup-restore-drill; cancel=true |
| disposable-migration-replay.yml | 14d2d6aff57e05f33eb286f65c58d0e9e473c14d | workflow_dispatch, pull_request, push | yes | — | — | no | disposable-migration-replay; cancel=true |
| feature-acceptance-midtrans.yml | c0c370326faefcdfc4c53a018e8d35f760b98d2e | pull_request, push, workflow_dispatch | yes | — | — | no | feature-acceptance-midtrans; cancel=true |
| internal-table-deny-policy-contract.yml | 71daf49cf9ffe2084c0da8a7e11181e3d25321cf | push, pull_request | no | — | — | no | none |
| procurement-receiving-contract.yml | 927469f9870fd40f329254d739eb10fafd583bf5 | pull_request, push | no | — | — | no | procurement-receiving-contract; cancel=false |
| procurement-requisition-contract.yml | 11a3a26355145049e2723064ff4623ae663d6b73 | push, pull_request | no | — | — | no | none |
| quality-checks.yml | fd1019125eb599c530bcf2293e8556d706535211 | push, pull_request, workflow_dispatch | yes | — | — | no | quality; cancel=true |
| reseller-e6-staging.yml | 803c701f72ae5c32969907bc56d3e03d69fd1d0d | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_ANON_KEY, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_OWNER_USER_ID, STAGING_RESELLER_USER_ID, STAGING_CASHIER_USER_ID, STAGING_CASHIER_EMAIL, STAGING_CASHIER_PASSWORD, STAGING_FINANCE_USER_ID, STAGING_FINANCE_EMAIL, STAGING_FINANCE_PASSWORD | no | reseller-e6-staging; cancel=true |
| staging-cashier-access-acceptance.yml | eb70bf5c2d8ed8a15b969ec52e4e2d0ac5d3194c | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_OWNER_USER_ID, STAGING_CASHIER_USER_ID | yes | staging-pos-acceptance; cancel=false |
| staging-cashier-pos-e6.yml | 84754c76d2cb6bf5a52e5961d8c7b5bde01447e7 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_OWNER_USER_ID, STAGING_CASHIER_USER_ID | yes | staging-pos-acceptance; cancel=false |
| staging-hr-onboarding-e2e.yml | a35564574dcab41655f553f0426c60f940767022 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_OWNER_USER_ID, STAGING_CASHIER_USER_ID | yes | staging-hr-onboarding-e2e; cancel=false |
| staging-kds-pos-stock-positive-e2e.yml | 6ba0bde6e15e4fed34ae5f7753d8efb2ce059681 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_CASHIER_USER_ID, STAGING_OWNER_USER_ID | yes | staging-pos-acceptance; cancel=false |
| staging-kitchen-kds-contract.yml | c1224b59cfcf48b78e1075e05a0035b09b043779 | pull_request, push | no | — | — | no | none |
| staging-migration-history-repair.yml | c0b2db50f2e9cec38a8e130217887fb412570d16 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, SUPABASE_ACCESS_TOKEN, STAGING_DB_PASSWORD | no | staging-migration-history-repair; cancel=false |
| staging-mutation-policy-audit.yml | 594f75bdd9e99be9abe7d4a63d1e0fc4c8fca2e1 | workflow_dispatch, schedule, pull_request, push | yes | — | — | no | staging-workflow-mutation-policy-audit; cancel=true |
| staging-owner-auth-repair.yml | b5d505a835c11ac310687f164b6845b6d9a27b2f | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_SERVICE_ROLE_KEY | no | none |
| staging-p0-public.yml | a9243163845e2a1f1ed189c00e4c1eb4f50e600c | workflow_dispatch, push | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_EDGE_FUNCTION_URL | yes | staging-public-p0-http; cancel=false |
| staging-p0-smoke.yml | 5ccfc2f8e6bf9c70150d774a141a4e0afd6de712 | workflow_dispatch, push | yes | staging | VERCEL_AUTOMATION_BYPASS_SECRET | yes | staging-p0-smoke; cancel=true |
| staging-pos-migration-version-reconciliation.yml | 862bd61f222d98df922cd6b1fff402d4dc831a29 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, SUPABASE_ACCESS_TOKEN, STAGING_DB_PASSWORD | no | staging-pos-migration-version-reconciliation; cancel=false |
| staging-procurement-positive-e2e.yml | 47e19de28534f34d3e68f613a89b67ebbfbc8fc8 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_OWNER_USER_ID, STAGING_BRANCH_MANAGER_USER_ID, STAGING_FINANCE_USER_ID | yes | staging-procurement-positive-e2e; cancel=false |
| staging-provision-it-identity.yml | 4a07aaa753a28ad0a7712d7a39caac736ddaf121 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_SERVICE_ROLE_KEY | no | staging-it-auth-identity-provisioning; cancel=false |
| staging-reseller-sales-order-e2e.yml | f059b520861965b061504a604534bf79d444681f | push, workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_ANON_KEY, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_RESELLER_USER_ID | no | reseller-sales-order-staging-e2e; cancel=false |
| staging-rest-deny-runtime.yml | 28bb75d0074fd64416768d8522691fd645431395 | pull_request, push | no | — | — | no | none |
| staging-runtime-cors-probes.yml | 1271bd502029c3d9b634425e092bd614e5d26806 | push, pull_request, workflow_dispatch | yes | — | — | no | none |
| staging-tenant-isolation-acceptance.yml | 89c1afe064a44dedd361ef3566c40da939bf7477 | workflow_dispatch | yes | staging | STAGING_SUPABASE_URL, STAGING_SUPABASE_PUBLIC_KEY, STAGING_SUPABASE_SERVICE_ROLE_KEY, STAGING_OWNER_USER_ID, STAGING_RESELLER_USER_ID, STAGING_BRANCH_MANAGER_USER_ID, STAGING_CASHIER_USER_ID, STAGING_FINANCE_USER_ID, STAGING_IT_USER_ID | yes | staging-tenant-isolation-acceptance; cancel=false |
| stock-transfer-tenant-boundary.yml | b654f45e29dbd1fe0330a1ad39fd8aab9308f6de | pull_request, push | no | — | — | no | stock-transfer-same-tenant-boundary; cancel=false |

## Critical findings

1. All staging mutation/E2E workflows are manual and protected by the staging environment. Keep this invariant.
2. The migration history repair workflow is manual/protected but still expects an old history baseline (134 applied plus one pending) and includes a history-repair/revert action. Live staging history is now 142. Do not dispatch until the workflow is rebased to exact live state and independently reviewed.
3. POS migration version reconciliation is also manual/protected; do not dispatch against stale assumptions.
4. Mutation-policy audit has a schedule trigger but is read-only. Keep it separate from business mutation.
5. Reseller sales-order E2E has push and manual triggers; ensure the push path cannot bypass explicit confirmation.
6. Owner-auth repair and IT identity provisioning use service-role secrets. Keep separate manual protected workflows, and do not expose those secrets through untrusted reusable-workflow callers.
7. Candidate branch reusable workflow files are not on staging and are not evidence of a completed consolidation.

## Proposed target: 18 workflow entrypoints

1. quality-and-feature-contracts: quality-checks + feature-acceptance-midtrans.
2. database-disposable-replay: disposable-migration-replay + crm-disposable-db + branch-operations-disposable-replay.
3. resilience-backup: disposable-backup-restore-drill.
4. branch-concurrency: 150-branch-concurrency.
5. security-contracts: internal-table-deny-policy-contract + staging-rest-deny-runtime + staging-runtime-cors-probes + staging-mutation-policy-audit.
6. procurement-contracts: procurement-receiving-contract + procurement-requisition-contract.
7. inventory-contracts: stock-transfer-tenant-boundary.
8. kitchen-contracts-and-e2e: staging-kitchen-kds-contract + staging-kds-pos-stock-positive-e2e; contract job remains push/PR, E2E job only workflow_dispatch.
9. buyer-and-public-smoke: staging-p0-public + staging-p0-smoke; separate public HTTP and authenticated browser jobs, secrets and artifacts.
10. pos-cashier-acceptance: staging-cashier-access-acceptance + staging-cashier-pos-e6; preserve both job/check names and artifacts.
11. hr-workforce-e6: staging-hr-onboarding-e2e.
12. reseller-e6: reseller-e6-staging + staging-reseller-sales-order-e2e; strict per-job event gates and staging environment.
13. procurement-e6: staging-procurement-positive-e2e.
14. tenant-isolation-e6: staging-tenant-isolation-acceptance.
15. migration-history-admin: staging-migration-history-repair + staging-pos-migration-version-reconciliation; separate jobs and confirmations.
16. owner-auth-admin: staging-owner-auth-repair.
17. it-identity-admin: staging-provision-it-identity.
18. migration-governance: source parity/replay/report job under quality-and-feature-contracts.

This target map is a design proposal, not an applied refactor. Before deleting old YAML, compare all triggers, path filters, dispatch inputs, job/check names, permissions, protected environments, secrets, concurrency, artifacts and retention. Run old and replacement workflows on the same commit and prove parity. The staging branch is currently unprotected, so establish branch protection before relying on required checks.

No workflow file was deleted or rewritten. No staging mutation workflow was dispatched.
