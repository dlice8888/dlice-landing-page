# Staging test identities — role-based model

Use only these identities; account identity follows the workflow or job function and is not derived from tenant naming.

| Identity | Scope |
|---|---|
| `STAGING_OWNER` | Platform Owner / HQ |
| `STAGING_RESELLER` | Reseller customer channel; not an employee job position |
| `STAGING_BRANCH_MANAGER` | Assigned branch(es), Branch Manager membership and job assignment |
| `STAGING_CASHIER` | Assigned POS branch, Cashier permissions only |
| `STAGING_FINANCE` | Finance Controller scope only |

The Finance identity must be a `branch_worker` profile with an active `finance` tenant membership, tenant permission `finance` only, and the `finance_controller` Head Office job position. Profile permissions are limited to `finance`, `reports`, and `audit`. Do not use `tenant_admin` or the legacy `finance_clerk` position for `STAGING_FINANCE`.
| `STAGING_IT` | Technical verification only; no admin profile, no tenant membership, no branch assignment, no operational permissions |

Provision employee identities (Branch Manager, Cashier, Finance Controller) through the staging Owner staff workflow with the correct job position, active membership, and active branch assignment. Provision Reseller through its customer-channel onboarding, not as an employee. The Reseller E6 acceptance fixture uses the separately approved disposable QA Reseller tenant; do not infer a reseller tenant from a generic QA tenant or from tenant labels. Keep the existing allowlisted Platform Owner account. Never insert directly into `auth.users`, reuse real staff credentials, or commit passwords/JWTs.

Provision `STAGING_IT` only through `.github/workflows/staging-provision-it-identity.yml`. It creates an Auth-only account through Supabase Auth Admin, sets `app_metadata.platform_owner` to boolean `false`, and verifies zero admin profiles, memberships, and branch assignments. The workflow is manual, staging-only, and requires explicit confirmation plus a unique email. It prints the resulting user ID; add that ID manually as `STAGING_IT_USER_ID` in the protected GitHub staging environment. Do not grant IT an operational profile or scope.

Required ID secrets:
- `STAGING_OWNER_USER_ID`
- `STAGING_RESELLER_USER_ID`
- `STAGING_BRANCH_MANAGER_USER_ID`
- `STAGING_CASHIER_USER_ID`
- `STAGING_FINANCE_USER_ID`
- `STAGING_IT_USER_ID`

Also configure `STAGING_SUPABASE_URL`, `STAGING_SUPABASE_PUBLIC_KEY`, `STAGING_SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_ACCESS_TOKEN` in the protected staging environment. The HR onboarding E2E derives branch and Cashier position from `STAGING_CASHIER_USER_ID`; that identity must have one active `branch_worker` profile, one active Cashier membership, and one effective active branch assignment. No fixed QA branch or position IDs are used. Never paste secret values into chat, source, issues, or logs.

## P01–P09 acceptance

- P01: Owner authentication and active Owner profile.
- P02: Branch Manager authentication, active profile, active Branch Manager membership and assignment.
- P03: IT authentication; technical identity only.
- P04: Branch Manager reads a non-empty inventory result for an active assigned branch whose tenant matches its active membership.
- P05: Branch Manager is denied both an unassigned branch in the same tenant and a branch belonging to a different tenant.
- P06: IT has no operational profile, zero tenant memberships, and zero branch assignments; DB confirms zero rows and the authenticated membership API is denied because IT has no operational profile.
- P07: IT is denied operational inventory action.
- P08: IT is denied direct REST/RLS branch data.
- P09: IT cannot invoke the server-only stock-transfer RPC.

No fixture-repair script may create or grant Branch Manager membership/assignment to IT. Do not enable either release gate until CI, P01–P09, positive-path E2E, and database reconciliation all pass. Production remains audit-only.


## Reseller E6 runner — role-based passwordless contract

The canonical workflow `.github/workflows/reseller-e6-staging.yml` runs `scripts/qa/reseller-e6-staging-role-based.mjs`. The old `scripts/qa/reseller-e6-staging.mjs` entrypoint is disabled and throws a deprecation error; it must not be restored to password-based login.

- Required identities are supplied only by `STAGING_OWNER_USER_ID`, `STAGING_RESELLER_USER_ID`, `STAGING_CASHIER_USER_ID`, and `STAGING_FINANCE_USER_ID` in the protected staging environment.
- The four identities must be distinct. The E6 runner never creates Auth users, sets passwords, or reads password/email secrets.
- Authenticated Cashier and Finance sessions use the existing-user passwordless magic-link helper. Sessions are tied to the configured Auth UUID and revoked for the Reseller identity after its channel preflight.
- Tenant, branch and job-position UUIDs are resolved from canonical stable slugs/codes at runtime: `staging-reseller`, `dlice-default`, `staging-isolation`, `STAGING-RESELLER-01`, `DLC-HQ`, `STAGING-ISOLATION-01`, `cashier`, and `finance_controller`.
- Cashier is validated as `branch_worker`, role `cashier`, POS-only membership/profile permissions, and exactly one active assignment to the Reseller QA POS branch.
- Finance is validated as `branch_worker`, role `finance` in the Reseller tenant with `["finance"]` only, a separate active D’Lice Internal Finance membership, and exactly one active `finance_controller` Head Office assignment at `DLC-HQ`. Profile permissions are restricted to `finance`, `reports`, and `audit`.
- Preflight is read-only. It does not create profiles, memberships, assignments or permission grants. Owner-authorized onboarding must be completed separately before setting `RESELLER_E6_FIXTURE_PROVISIONING_READY=true`.
- Keep the workflow manual, staging-only, and guarded by `confirm_staging_mutations=true`. Never execute against Production.


## Live staging identity preflight — 2026-12-09

Read-only Supabase checks found:

- Six active Auth users and 75 banned users; the five non-Owner active identities are not mapped to canonical role labels in the inspected metadata.
- Two active tenant-membership rows exist across the Standard and dedicated Reseller QA tenants, but they belong to **one distinct Auth user** with the `tenant_owner` role in both tenants.
- Only one active `admin_profiles` row exists (Owner); the 73 `sales_admin` profiles are inactive.
- There are zero effective active branch assignments.

Consequently, the current Reseller tenant membership is not a distinct `STAGING_RESELLER` identity. The E6 runner must never reuse `STAGING_OWNER_USER_ID` as `STAGING_RESELLER_USER_ID`; it currently lacks that explicit guard. Provision a separate Reseller Auth identity and its own active operational profile before E6. Cashier, Finance Controller, and Branch Manager positive-path identities are also not yet provisioned. P01–P09 have not been executed; do not treat these preflight counts as probe results.
