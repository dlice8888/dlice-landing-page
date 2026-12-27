# Omnibus PR #482 source disposition — 2026-12-28

Source tree audited: PR #482 head `29b7b759cb3c365711c12f95489e00491a801231`.
Comparison target for the original omnibus audit: Staging `9769ff9a104c3f09ebda3569b4ac3f65a402c832`; current Staging after Domain 02/03/07 integration and this archive is `4c3bcc12d55b1d993a7f80e32de47b8570de50c9`.

## Preserved, but not executable

The following unique source artifacts are preserved byte-for-byte under this archive:

- `20261216005000_staging_machine_session_issuance_audit.sql`
- `pos_checkout_lifecycle.test.sql`
- `pos_hq_manual_payment_cross_tenant.test.sql`
- `pos_hq_manual_payment_runtime.test.sql`
- `staging-migration-history-repair-contract.test.mjs` (preserved under `docs/test-source-archive/20261228/`)

They are not copied into `supabase/migrations/` or `supabase/tests/` because their preconditions are not met by current Staging:

1. **OIDC session issuance audit migration** — the current broker is not wired into the master workflow as a dedicated job. Current `docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md` requires protected Environment identity, `id-token: write`, dedicated A/B isolation probes, configured pre-existing Auth fixtures, and approved deployment before activation. The migration is retained as a deferred candidate, not part of the active 185-version source baseline.
2. **POS checkout lifecycle pgTAP** — expects a live split-tender RPC and related ledger schema. Current POS policy intentionally keeps split tender fail-closed pending provider verification; the standalone split-tender Edge route was removed. Current active POS contracts assert that boundary.
3. **HQ manual-payment cross-tenant pgTAP and runtime tests** — enable bank transfer in `payment_settings` and assert Standard/Reseller manual-payment paths that are not enabled in current payment policy. These tests are retained as historical candidate coverage, not executable acceptance evidence.

## Current replacements / ownership

- POS lifecycle and fail-closed Edge route contract: Domain 02 PR #452.
- Finance/reseller payment and settlement lifecycle: Domain 11 PR #474.
- Delivery/POD and revenue-recognition lifecycle: Domain 09 PR #478.
- Single master acceptance workflow and security gates: current Staging master workflow, not the old omnibus PR branch.
- OIDC trust-claim unit tests and broker implementation: current Staging versions of `claims.ts`, `claims_test.ts`, and `docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md`; these supersede the older PR #482 versions.


## Additional source provenance from PR #164 and PR #221

PR #221 head `14bf9dd53986026b6eb38efff80759f820d422a0` contributed the following historical migration candidates and audit snapshots, all preserved byte-for-byte under `legacy-2026-11-29/`:
- Tenant/BOM POS allocation candidate `20261129133000`.
- Pre-hardening active-product publication candidate `20261129170000`.
- Original cash receipt/Finance finalization candidate `20261129172425`.
- Original KDS ticket-item tenant-scope candidate `20261129172429`.
- Original Admin profile audited Owner guard candidate `20261129172431`.
- Historical migration manifest, POS source/database crosswalk, parent integration checkpoint and README.
- The 2026-12-05 Staging total audit snapshot is preserved under `docs/audit/archive/2026-12-05/`.

The canonical current source files are not overwritten by these historical variants: POS single-cash allocation remains `20261129133000`; catalog publication guard remains `20261129170000`; POS cash receipt/Finance finalization, KDS ticket scope and Admin profile guard remain in their current canonical forward source versions. These archived originals are provenance, not executable migrations.

PR #164 head `80080ea7c21dca746915d4d2d3a6dfe08b44fffb` also contained legacy staging helper scripts. They are preserved under `docs/test-source-archive/20261228/`:
- `tenant-fixture-discovery.mjs`
- `bootstrap-qa-accounts.mjs`
- `run-p0-with-login.mjs`
- `tenant-isolation-existing-identity.mjs`

The old bootstrap/login helpers are not executable acceptance paths: the consolidated workflow separates read-only P0/P01–P15 from explicitly confirmed identity provisioning and business-flow mutations. Order Management cancellation/cutoff pgTAP and timezone contracts are carried by Domain 03 PR #284; POS lifecycle and refund migration contracts are carried by Domain 02 PR #452. The two additional legacy workflow paths from PR #164 are mapped in `docs/audit/WORKFLOW_CONSOLIDATION_32_TO_1_20261228.md`.

## Migration inventory impact

No active migration version is added by this archive. Current source/remote inventory is 185 source versions, 180 remote applied, zero remote-only, and five exact source-only migrations: `20261129170000`, `20261223160000`, `20261224120000`, `20261227162100`, `20261228120000`. The OIDC candidate is preserved outside the executable migration directory and does not change that count.

No hosted migration, Auth mutation, payment-setting mutation, Edge deployment, release-gate change, or Production action was performed.
