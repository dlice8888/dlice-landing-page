# Workflow consolidation evidence: 43 distinct legacy YAMLs to one master — 2026-12-28

## Exact source snapshots

- Legacy workflow source A: PR #278 head `23b28236ed42be331c134c5c763e8ff54b13ed36` — **30** YAML files.
- Legacy workflow source B: PR #164 head `80080ea7c21dca746915d4d2d3a6dfe08b44fffb` — **23** YAML files.
- PR #469 exact source tree: **32** YAML files.
- PR #278 and PR #164 share **21** workflow paths; PR #164 contributes two unique paths (`staging-auth-tenant-negative.yml`, `staging-p0-http.yml`).
- PR #469 contributes **11 additional unique paths** beyond the PR #278/#164 union.
- Union of distinct legacy workflow YAML paths across all three source snapshots: **43**.
- Current Staging target: `630bc8789696f5423fb71ed0e53557a4319e49fc`.
- Current active workflow YAML count on that exact Staging tree: **1** — `.github/workflows/dlice-master-staging-acceptance.yml`.
- Current master workflow contains **40 jobs**. The single workflow references the consolidated quality action and retains dedicated job boundaries.

This is a verifiable **43-to-1** consolidation across the three exact source snapshots. The user-requested 32-file PR #469 snapshot is itself fully represented; the complete union across PR #278, #164 and #469 contains 43 distinct YAML paths, so none of the extra source workflows are silently omitted.

## Workflow-to-master job map

| Legacy workflow | Current master job(s) | Disposition |
|---|---|---|
| `150-branch-concurrency.yml` | `branch-concurrency` | Moved |
| `branch-operations-disposable-replay.yml` | `branch-operations-disposable-replay` | Moved |
| `crm-disposable-db.yml` | `crm-disposable-replay` | Moved |
| `disposable-backup-restore-drill.yml` | `backup-restore` | Moved |
| `disposable-migration-replay.yml` | `disposable-migration-replay` | Moved |
| `feature-acceptance-midtrans.yml` | `feature-evidence-acceptance`, `midtrans-provider-contracts` | Split into dedicated jobs |
| `internal-table-deny-policy-contract.yml` | `internal-table-deny-policy-contract` | Moved |
| `procurement-receiving-contract.yml` | `procurement-receiving-contract` | Moved |
| `procurement-requisition-contract.yml` | `procurement-requisition-contract` | Moved |
| `quality-checks.yml` | `quality-contracts` + shared `quality-suite` action | Consolidated |
| `reseller-e6-staging.yml` | `authenticated-reseller-e6` | Moved; remains gated |
| `staging-apply-approved-migrations.yml` | `migration-reconciliation` | Folded into exact-set dry-run and separately confirmed apply step |
| `staging-cashier-access-acceptance.yml` | `cashier-access-verification` | Moved; read-only |
| `staging-cashier-pos-e6.yml` | `cashier-pos-e6` | Moved; explicit mutation confirmation |
| `staging-hr-onboarding-e2e.yml` | `authenticated-e6` | Moved into combined HR/POS/KDS/Inventory/Finance E6 |
| `staging-kds-pos-stock-positive-e2e.yml` | `cashier-pos-e6` | Consolidated with cashier E6 to avoid duplicate business-flow mutation |
| `staging-kitchen-kds-contract.yml` | `kitchen-kds-offline-contract` | Moved |
| `staging-migration-history-repair.yml` | No mutating equivalent | **Retired intentionally**: no automatic history repair; ambiguous/remote-only history remains fail-closed |
| `staging-mutation-policy-audit.yml` | `mutation-policy` | Moved |
| `staging-owner-auth-repair.yml` | `owner-auth-repair` | Moved; explicit existing-user UUID and Owner confirmation |
| `staging-p0-public.yml` | `public-p0` | Moved; read-only |
| `staging-p0-smoke.yml` | `browser-smoke` | Moved |
| `staging-pos-migration-version-reconciliation.yml` | `migration-reconciliation` | Read-only source/history reconciliation; legacy metadata repair retired |
| `staging-procurement-positive-e2e.yml` | `procurement-positive-e2e` | Moved; separate Procurement mutation confirmation |
| `staging-provision-it-identity.yml` | `staging-it-identity-provisioning` | Moved; explicit identity confirmation |
| `staging-reseller-sales-order-e2e.yml` | `authenticated-reseller-order` | Moved; E6-gated |
| `staging-rest-deny-runtime.yml` | `rest-deny` | Moved; read-only |
| `staging-runtime-cors-probes.yml` | `cors-probes` | Moved; read-only |
| `staging-tenant-isolation-acceptance.yml` | `tenant-isolation` | Moved; P01–P15 remain fail-closed |
| `staging-auth-tenant-negative.yml` (PR #164 only) | `tenant-isolation` | Superseded: old push-based credential probe replaced by manual-only protected P01–P15 |
| `staging-p0-http.yml` (PR #164 only) | `public-p0`, `browser-smoke`, and Domain 03 timezone contracts | Superseded by read-only P0 and separately gated identity provisioning |
| `executive-command-center.yml` (PR #469 only) | `owner-command-center-contract`, `owner-command-center-runtime` | Moved |
| `pos-checkout.yml` (PR #469 only) | `cashier-access-verification`, `cashier-pos-e6` | Moved; E6 remains gated |
| `procurement-supplier.yml` (PR #469 only) | `procurement-requisition-contract`, `procurement-receiving-contract`, `procurement-contract` | Moved |
| `reseller-sales-pricing.yml` (PR #469 only) | `owner-import`, `resolver-boundaries`, `authenticated-reseller-order`, `authenticated-reseller-e6`, `provision-reseller-permission-fixture` | Split into contracts and gated E6 jobs |
| `reusable-node-contract.yml` (PR #469 only) | `quality-contracts` + shared `quality-suite` action | Consolidated |
| `reusable-postgres-qa-script.yml` (PR #469 only) | `disposable-migration-replay`, `branch-operations-disposable-replay`, `crm-disposable-replay`, `backup-restore` | Consolidated |
| `staging-e6-fixture-cleanup.yml` (PR #469 only) | `e6-fixture-cleanup` | Moved; destructive cleanup remains gated |
| `staging-migration-reconciliation.yml` (PR #469 only) | `migration-reconciliation` | Moved; read-only by default |
| `staging-pr308-readonly-tenant-acceptance.yml` (PR #469 only) | `tenant-isolation` | Superseded by manual-only protected P01–P15 |
| `staging-qa-finance-controller-provisioning.yml` (PR #469 only) | `qa-finance-controller-provisioning` | Moved; provisioning requires explicit confirmation |
| `staging-scheduled-mutation-gate.yml` (PR #469 only) | `mutation-policy` plus separately gated positive-flow jobs | Scheduled mutations retired; no cron mutation path |
| `stock-transfer-tenant-boundary.yml` | `stock-transfer-tenant-boundary` | Moved |

## Security boundary preserved or strengthened

- One trusted `workflow_dispatch` entry point; exact `refs/heads/staging` and fixed Staging Supabase project.
- All workflow permissions are job-scoped and minimized; OIDC is not used as an unguarded substitute for protected environment controls.
- Migration reconciliation is read-only by default. Hosted apply requires a separate explicit input, exact pending-set preflight and dry-run.
- Historical migration metadata repair is not carried forward as an automatic job.
- P01–P15 require the explicit read-only reconciliation input and report expected fail-closed conditions as BLOCKED.
- Authenticated E6 and business-flow mutations require their own explicit confirmation inputs and successful prerequisite gates.
- Backup/restore and 150-branch concurrency are disposable preflight jobs; no production data or production project is targeted.
- Skipped jobs remain SKIPPED/BLOCKED, never converted to PASS by the consolidated summary.

## Evidence limits

The workflow tree and job mapping prove structural consolidation and source ownership. They do not prove that every job passed at a particular candidate SHA. Exact-SHA job outcomes remain in GitHub Actions run evidence. Current Staging runs show disposable replay, backup/restore and concurrency results separately; P01–P15 and authenticated E6 have not been run on the final candidate and must not be reported as PASS.
