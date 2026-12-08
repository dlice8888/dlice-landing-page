# Staging HR Authenticated Onboarding E2E

## Scope
A manual, staging-only end-to-end acceptance that authenticates an existing Platform Owner and creates one test employee in the dedicated `QA-DLICE-A` branch using the production-equivalent HR onboarding Edge action.

## Preconditions
Configure these secrets in the GitHub Environment named `staging`:
- `STAGING_SUPABASE_URL` = `https://higoadrzxnhzbbwhdbmh.supabase.co`
- `STAGING_SUPABASE_PUBLIC_KEY`
- `STAGING_SUPABASE_SERVICE_ROLE_KEY`
- `STAGING_PLATFORM_OWNER_USERNAME`
- `STAGING_PLATFORM_OWNER_PASSWORD`

The workflow validates the exact project URL and service-role key format before any mutation. Credentials are read only from the protected GitHub Environment and are never written to logs or artifacts.

## Execution
1. Open GitHub Actions → **Staging HR Authenticated Onboarding E2E**.
2. Select branch `staging`.
3. Set `confirm_staging_mutations=true`.
4. Run the workflow and retain the sanitized `staging-hr-onboarding-e2e-<run id>` artifact.

## Data created
Each run creates one unique confirmed Auth identity and one active branch-worker employee in `QA-DLICE-A`, using the active Cashier job position. The test record is intentionally retained to preserve the append-only hire and audit evidence. It does not delete the Auth user, alter Auth metadata, seed another tenant, or mutate production.

## Assertions
The script verifies:
- Platform Owner login succeeds through the `admin-login` Edge action.
- `erp-hr-onboard-employee` returns a successful result.
- The new Auth identity has an active `branch_worker` profile.
- Tenant membership is active and its role/permissions are derived from the selected job position.
- Branch assignment and HR employee record match the QA branch, tenant, position, employee number and hire date.
- An append-only `hire` lifecycle event and `hr.employee.onboarded` audit event exist.
- Only sanitized IDs and pass/fail evidence are written to the artifact.

## Limitations
This workflow proves the authenticated hire/onboarding path only. Transfer, leave, termination and reactivation still require separate lifecycle scenarios with distinct actors and independent approvals. It does not release tenant isolation or public tenant routing.
