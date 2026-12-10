# Retired staging cash-tender backfill

The original one-off backfill script is retained here for provenance only and is not executable from any active workflow.

**Do not run it.** The database RPC checks that the fiscal period is OPEN, but the script/RPC path does not prove a separate Finance Controller approval. The prior cashier workflow also invoked it automatically after a successful Cashier access test; that coupling has been removed.

A replacement is blocked until all of the following exist and are independently reviewed:

1. An authenticated Finance Controller identity with active Finance tenant membership and the active Head Office assignment at `DLC-HQ`.
2. An explicit approval record identifying the exact historical sales, amounts, tenant, branch, and open fiscal period.
3. An audited server-side approval action and atomic one-time consumption by the backfill RPC.
4. A manual staging-only workflow requiring explicit confirmation and verifying the approval record and period status immediately before execution.
5. End-to-end reconciliation of tender, receipt, settlement, cash ledger, and general ledger without duplicate writes.

No historical cash tender backfill was run during the role-based identity refactor. Production remains untouched.


## Retired Tenant A/B fixture automation

The former QA-account bootstrap, existing-identity isolation test, Tenant A/B fixture discovery helper, and Tenant B extra-membership cleanup script are archived for provenance only. Their active scripts, contracts, and manual workflows have been removed. They must not be run or reintroduced; current staging tests use role identities (`STAGING_OWNER`, `STAGING_RESELLER`, `STAGING_BRANCH_MANAGER`, `STAGING_CASHIER`, `STAGING_FINANCE`, `STAGING_IT`) and discover tenant/branch scope from actual memberships and job assignments.


## Retired legacy P0 HTTP workflow

The former `staging-p0-http.yml` workflow and `run-p0-with-login.mjs` runner depended on password-based disposable identities and fixed Tenant A/B branch fixtures. They have been removed from executable workflow/test paths and preserved here as:
- `staging-p0-http-tenant-a-b.yml`
- `run-p0-with-login-tenant-a-b.mjs`

Do not dispatch or restore them. The current role-based, read-only P01–P09 tenant/branch probes are the only isolation acceptance path. They require real, distinct staging identities and verified memberships/assignments; missing prerequisites must produce BLOCKED, never PASS.
