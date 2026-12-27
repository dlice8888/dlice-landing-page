# Omnibus PR #482 source disposition — 2026-12-28

This archive preserves the unique Domain 18 security/OIDC artifacts from PR #482. It is not an executable migration directory.

## Source lineage and disposition

- Original PR #482 head: `29b7b759cb3c365711c12f95489e00491a801231`.
- The OIDC audit migration `20261216005000_staging_machine_session_issuance_audit.sql` is retained byte-for-byte here and is not copied into `supabase/migrations/`.
- The updated trust-boundary and release-prerequisite documentation is carried by Domain 18 PR #517 in `docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md`.
- POS checkout lifecycle and HQ manual-payment candidate pgTAP files from the same omnibus PR were transferred byte-for-byte into Domain 02 PR #452 under `docs/test-source-archive/20261228/`. They remain archive-only because the old split-tender and HQ-wide Standard payment preconditions are not active policy.

## Migration inventory

Current Staging source baseline before the open Domain 07 PR #279: 184 unique migrations; remote applied history: 180; remote-only: 0; four exact source-only versions.

If Domain 07 PR #279 merges with its forward ACL hardening migration `20261228120000`, source becomes 185 with five pending versions:
- `20261129170000`
- `20261223160000` (#474)
- `20261224120000` (#478)
- `20261227162100`
- `20261228120000` (#279)

The archived OIDC candidate `20261216005000` is intentionally not included in either active count. Do not activate it until the workflow has a dedicated, reviewed OIDC broker job, protected Environment identity, `id-token: write`, A/B isolation probes, configured pre-existing Auth fixtures, disposable RLS/ACL replay and approved Edge deployment.

## Safety boundary

No Auth identities, memberships, branch assignments, Function secrets, hosted migrations, Edge deployments, release gates or Production data were changed. The OIDC broker remains documentation/source-provenance only and does not replace P01–P15 or authenticated E6.
