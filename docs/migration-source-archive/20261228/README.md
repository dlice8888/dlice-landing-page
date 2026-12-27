# Omnibus PR #482 source disposition — 2026-12-28

Source tree audited: PR #482 head `29b7b759cb3c365711c12f95489e00491a801231`.
Comparison target: current Staging `9769ff9a104c3f09ebda3569b4ac3f65a402c832`.

## Preserved, but not executable

The following unique source artifacts are preserved byte-for-byte under this archive:

- `20261216005000_staging_machine_session_issuance_audit.sql`
- `pos_checkout_lifecycle.test.sql`
- `pos_hq_manual_payment_cross_tenant.test.sql`
- `pos_hq_manual_payment_runtime.test.sql`
- `staging-migration-history-repair-contract.test.mjs` (preserved under `docs/test-source-archive/20261228/`)

They are not copied into `supabase/migrations/` or `supabase/tests/` because their preconditions are not met by current Staging:

1. **OIDC session issuance audit migration** — the current broker is not wired into the master workflow as a dedicated job. Current `docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md` requires protected Environment identity, `id-token: write`, dedicated A/B isolation probes, configured pre-existing Auth fixtures, and approved deployment before activation. The migration is retained as a deferred candidate, not part of the active 184-version source baseline.
2. **POS checkout lifecycle pgTAP** — expects a live split-tender RPC and related ledger schema. Current POS policy intentionally keeps split tender fail-closed pending provider verification; the standalone split-tender Edge route was removed. Current active POS contracts assert that boundary.
3. **HQ manual-payment cross-tenant pgTAP and runtime tests** — enable bank transfer in `payment_settings` and assert Standard/Reseller manual-payment paths that are not enabled in current payment policy. These tests are retained as historical candidate coverage, not executable acceptance evidence.

## Current replacements / ownership

- POS lifecycle and fail-closed Edge route contract: Domain 02 PR #452.
- Finance/reseller payment and settlement lifecycle: Domain 11 PR #474.
- Delivery/POD and revenue-recognition lifecycle: Domain 09 PR #478.
- Single master acceptance workflow and security gates: current Staging master workflow, not the old omnibus PR branch.
- OIDC trust-claim unit tests and broker implementation: current Staging versions of `claims.ts`, `claims_test.ts`, and `docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md`; these supersede the older PR #482 versions.

## Migration inventory impact

No active migration version is added by this archive. Current source/remote inventory remains 184 source versions, 180 remote applied, zero remote-only, and four exact source-only migrations. The OIDC candidate is preserved outside the executable migration directory and does not change that count.

No hosted migration, Auth mutation, payment-setting mutation, Edge deployment, release-gate change, or Production action was performed.
