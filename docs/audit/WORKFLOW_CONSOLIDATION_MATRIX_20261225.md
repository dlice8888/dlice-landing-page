# Staging workflow consolidation matrix — 2026-12-25

Repository: `dlice8888/dlice-landing-page`
Inspected ref: `staging`
Target operating set: exactly 1 workflow YAML under `.github/workflows/`.
Safety: no workflow deletion is authorized by this inventory. Preserve all semantics before moving any entrypoint. Production remains untouched; tenant/public release gates remain false.

## Inventory and disposition

| # | Existing workflow | Current role / preserved behavior | Consolidation destination |
|---:|---|---|---|
| 1 | `150-branch-concurrency.yml` | Disposable PostgreSQL 150-branch concurrency QA script; push/PR/manual triggers. | Master workflow job `qa-150-branch-concurrency`; retain its script and artifact semantics. |
| 2 | `branch-operations-disposable-replay.yml` | Isolated local Supabase migration replay + Branch Operations pgTAP. | Master workflow job `db-branch-operations-replay`; disposable DB only. |
| 3 | `crm-disposable-db.yml` | Isolated CRM migration replay, tenant fixture, DB/security tests. | Master workflow job `db-crm-replay`; preserve branch push and PR path filters. |
| 4 | `disposable-backup-restore-drill.yml` | PostgreSQL 17 dump/restore rehearsal against disposable DB. | Master workflow job `qa-disposable-backup-restore`; never represent as hosted Staging backup. |
| 5 | `disposable-migration-replay.yml` | Canonical disposable Supabase migration replay and associated runtime/pgTAP checks. | Master workflow job `db-canonical-migration-replay`; preserve exact candidate SHA and cleanup. |
| 6 | `executive-command-center.yml` | Owner Command Center contracts and trusted Staging read-only Owner/non-owner runtime check. | Master workflow job `domain-executive`; retain separate PR contract vs trusted push runtime boundary. |
| 7 | `feature-acceptance-midtrans.yml` | Feature evidence acceptance and Midtrans provider/DB contracts. | Master workflow job `feature-evidence-midtrans`; preserve stable check contexts. |
| 8 | `internal-table-deny-policy-contract.yml` | Server-only table deny-policy contract. | Master workflow job `security-deny-policy`. |
| 9 | `pos-checkout.yml` | Manual Staging access verification and separately confirmed POS E6 mutations; protected environment, fixed project, identity checks and evidence artifacts. | Master workflow jobs `pos-access-readonly` and `pos-e6-mutation`; retain two independent confirmations and all preflights. |
| 10 | `procurement-supplier.yml` | Procurement requisition and receiving contracts with stable check contexts. | Master workflow job `domain-procurement-contracts`. |
| 11 | `quality-checks.yml` | Broad dependency-free quality, feature matrix, release/security/domain contract suite. | Master workflow job `quality-contracts`; preserve every command and fail-fast semantics. |
| 12 | `reseller-sales-pricing.yml` | Owner price import, reseller tier boundaries, Cookies and reseller E2E gates, multiple independent confirmations and protected environment. | Master workflow jobs split by read-only contract vs each separately confirmed mutation lane; never collapse confirmations into one broad approval. |
| 13 | `reusable-node-contract.yml` | Reusable Node contract runner with exact checkout ref, Node version, optional public Staging config. | Inline equivalent job template or composite action outside `.github/workflows/`; reusable workflow YAML cannot remain if count must be exactly one. |
| 14 | `reusable-postgres-qa-script.yml` | Reusable PostgreSQL 17 disposable QA script runner. | Inline equivalent service/job or composite action outside `.github/workflows/`. |
| 15 | `staging-e6-fixture-cleanup.yml` | Manual-only fixture dry-run / deletion with explicit typed confirmation, 72-ID allowlist, FK preflight, fixed Staging target. | Master workflow job `staging-e6-fixture-cleanup`; retain dry-run default and destructive second confirmation. |
| 16 | `staging-hr-onboarding-e2e.yml` | Manual confirmed HR onboarding + POS/KDS/Inventory/Finance E6; protected Staging and artifacts. | Master workflow job `staging-hr-e6`; no identity creation without explicit confirmation. |
| 17 | `staging-kds-pos-stock-positive-e2e.yml` | Manual confirmed Cashier POS/payment/KDS/stock/cash/shift E2E; BLOCKED artifact on preflight failure. | Master workflow job `staging-kds-pos-stock-e6`; preserve BLOCKED vs FAIL. |
| 18 | `staging-kitchen-kds-contract.yml` | Kitchen KDS offline contract with stable check context. | Master workflow job `domain-kitchen-contract`. |
| 19 | `staging-migration-reconciliation.yml` | Manual trusted-Staging, read-only Supabase migration source/history reconciliation. | Master workflow job `staging-migration-readonly`; preserve exact count/versions, zero pending/remote-only, and no DDL/apply. |
| 20 | `staging-mutation-policy-audit.yml` | Manual + daily schedule + selective PR/push policy-only audit; verifies mutation gate separation. | Master workflow job `mutation-policy-audit`; retain schedule and ensure it never receives Staging secrets. |
| 21 | `staging-owner-auth-repair.yml` | Manual guarded Auth Admin metadata repair for an existing Owner identity. | Master workflow job `owner-auth-repair`; trusted Staging, explicit yes, exact existing UUID and protected environment. |
| 22 | `staging-p0-public.yml` | Public P0 HTTP/CORS/anonymous RLS probes against exact Preview origin. | Master workflow job `public-p0-http`; preserve strict origin allowlist and non-mutating behavior. |
| 23 | `staging-p0-smoke.yml` | Desktop/mobile browser smoke against exact staging Preview URL with Vercel bypass secret. | Master workflow job `browser-p0-smoke`; keep protected environment and no Production origin. |
| 24 | `staging-pr308-readonly-tenant-acceptance.yml` | Legacy branch-specific read-only auth and P01–P09 acceptance. | Port only after branch/PR provenance is resolved; do not silently drop a branch-specific acceptance path. |
| 25 | `staging-procurement-positive-e2e.yml` | Manual confirmed positive P2P procurement E2E with existing Owner/Branch Manager/Finance identities and reconciliation artifact. | Master workflow job `procurement-positive-e2e`; preserve QA-prefix and separate identity checks. |
| 26 | `staging-provision-it-identity.yml` | Manual explicitly confirmed creation of Auth-only Staging IT identity. | Master workflow job `provision-it-identity`; require trusted Staging and typed boolean confirmation. |
| 27 | `staging-qa-finance-controller-provisioning.yml` | PR-only script contracts plus separately confirmed provisioning of existing QA Finance identity through audited HR RPC. | Master jobs `finance-provision-contract` and `finance-provision-staging`; preserve split trigger and confirmation. |
| 28 | `staging-rest-deny-runtime.yml` | Direct-client REST deny policy runtime contract with fixed public Staging URL/key. | Master workflow job `rest-deny-runtime`; do not add service-role credentials. |
| 29 | `staging-runtime-cors-probes.yml` | Runtime exact-origin/foreign-origin/no-Origin CORS probes. | Master workflow job `runtime-cors`; preserve all three cases and exact status/header assertions. |
| 30 | `staging-scheduled-mutation-gate.yml` | Contract proving positive-path mutation workflows cannot run automatically. | Master workflow job `scheduled-mutation-policy-contract`. |
| 31 | `staging-tenant-isolation-acceptance.yml` | Manual trusted-Staging P01–P15 + auth + cross-module probes; protected environment; explicit release flags false; sanitized evidence. | Master workflow job `protected-p01-p15`; preserve read-only probes and PASS/FAIL/BLOCKED/SKIPPED classification. |
| 32 | `stock-transfer-tenant-boundary.yml` | Disposable PostgreSQL same-tenant trigger, API authorization and concurrent tenant-reassignment race regression. | Master workflow job `stock-transfer-boundary`; preserve disposable Postgres 17 service and race test. |

## Hard requirements before deleting any of the 31 non-master YAML files

1. Fetch and diff each original file against its exact replacement in the master workflow or a composite action under a non-workflow directory.
2. Preserve every trigger, branch/path filter, workflow_dispatch input, default, required confirmation, job-level `if`, concurrency group/cancel policy, timeout, permissions, protected environment, secret scope, checkout SHA/ref, action pin, command, continue-on-error behavior, output, artifact name/path/retention and stable check name.
3. Keep all Staging mutation workflows manual-only on `refs/heads/staging`, with required boolean confirmation defaulting false and fixed project URL. No candidate PR or branch receives Staging secrets.
4. Keep policy-only/scheduled audit separate from any credentialed or mutating job. Do not let the consolidated workflow attach the Staging environment to unrelated jobs.
5. Keep disposable migration replay, backup/restore and PostgreSQL QA isolated from hosted Staging. A disposable drill is not proof of a hosted backup.
6. Preserve P01–P15 evidence and its original SHA; a new run must not overwrite or relabel old evidence.
7. A required closed-gate outcome is `BLOCKED`, not `FAIL`, authorization denial, or `PASS`. Do not send business payloads to make CI green.
8. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until every release criterion is certified.
9. Run all contract suites on the exact candidate SHA after consolidation. Confirm required branch protection/check contexts before removing legacy workflows.
10. Delete legacy workflow YAMLs only in the same reviewed PR that contains their verified replacements and exact-SHA CI evidence.

## Current decision

This matrix is an inspected inventory and migration plan, not proof that consolidation is complete. At inspection, `.github/workflows/` contained 32 YAML files. The master orchestrator in PR #481 does not yet satisfy the literal one-file target because it calls reusable workflow YAMLs and the other 31 entrypoints remain present. No workflow has been deleted by this change.
