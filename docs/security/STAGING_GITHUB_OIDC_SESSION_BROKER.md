# Staging GitHub OIDC session broker

## Scope

This is a staging-only helper for issuing short-lived Supabase sessions to two **pre-existing** Auth users. It does not create Auth users, tenants, memberships, roles, or branch assignments. It does not bypass Supabase Auth: the Edge Function verifies a GitHub Actions OIDC JWT and then exchanges a one-time Supabase magic-link token for an ordinary user session.

The helper is **not yet wired into the master workflow**. The existing P01–P15 job continues to use its separately protected role fixtures and must not be assumed to consume these Tenant A/B sessions.

## Trust boundary

- The endpoint rejects non-POST requests and browser-origin requests.
- GitHub's JWKS, issuer and audience are verified cryptographically.
- Claims are bound to the exact repository, immutable repository/owner IDs, `refs/heads/staging`, the protected `staging` environment, `workflow_dispatch`, and `.github/workflows/dlice-master-staging-acceptance.yml`.
- The broker maps slots A/B to two different pre-existing Auth UUIDs stored as Supabase Function secrets.
- The Auth identity must exist and have an active `sales_admin` profile; the user must have exactly one active tenant membership with role `branch_manager`.
- A uniqueness record binds run ID, run attempt, JTI and tenant slot to prevent replay. The audit table has RLS enabled and no client grants; only `service_role` can access it.
- The service-role key remains inside the managed Edge Function environment. No service-role token is returned to the workflow.

## Required Supabase Function secrets

- `GITHUB_REPOSITORY_ID`: immutable GitHub repository ID.
- `GITHUB_OWNER_ID`: immutable GitHub owner ID.
- `STAGING_TENANT_A_USER_ID`: existing Auth UUID for Tenant A.
- `STAGING_TENANT_B_USER_ID`: a different existing Auth UUID for Tenant B.

Do not put these values in Git or workflow YAML. Do not create or repair identities through this function.

## Release prerequisites

The migration candidate `20261216005000_staging_machine_session_issuance_audit.sql` from omnibus PR #482 is preserved byte-for-byte at `docs/migration-source-archive/20261228/20261216005000_staging_machine_session_issuance_audit.sql`; it is intentionally not in the executable `supabase/migrations/` directory or current 185-version source baseline (180 remote applied; five pending source-only migrations). It must remain pending until the following prerequisites are met (the candidate remains archived outside the executable migration directory):
1. Its dependency, RLS, ACL and replay behavior pass disposable Supabase tests.
2. The master workflow gains a dedicated job with `id-token: write`, protected Staging environment, exact workflow identity and a read-only A/B isolation probe.
3. The Edge Function is reviewed, configured with the four Function secrets, and deployed to Staging through an approved deployment path.
4. P01–P15 and E6 remain independently gated; this broker is not evidence that those probes passed.

No hosted migration, function deployment, Auth mutation or release-flag change is performed by this PR. Production remains untouched.
