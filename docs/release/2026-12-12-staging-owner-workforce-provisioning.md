# D'Lice staging Owner and workforce provisioning — 2026-12-12

## Current read-only staging evidence
- One active Owner profile exists.
- Its Supabase Auth `raw_app_meta_data.platform_owner` claim is a JSON boolean `true`.
- One active Owner tenant membership exists.
- The Edge Function also requires the Owner UUID to be present in the server-managed `DLICE_PLATFORM_OWNER_USER_IDS` allowlist. The secret value is not readable through the connected tools, so the dual-source Owner login check remains to be proven by an authenticated Owner session.
- The one-time `admin-bootstrap-owner` action is closed when an Owner profile already exists. Do not call it to create a second Owner.
- The active job-position catalog includes `finance_controller`, `finance_clerk`, and `cashier`; the required Finance and Cashier assignments do not yet exist.
- Current active assignment counts: Branch Manager 1; Finance Controller 0; Finance Clerk 0; Cashier 0.
- `hr_employee_records` is empty. No workforce identity or employee record was created by this work.

## Official Owner and Auth paths already implemented
1. Existing Owner Auth claim repair is through the staging-only GitHub workflow `Staging Owner Auth Admin repair` and `scripts/set-staging-platform-owner.mjs`. It reads `STAGING_OWNER_USER_ID` from the protected GitHub staging Environment, verifies the same existing active Owner profile, and updates only Auth `app_metadata.platform_owner=true` using Supabase Auth Admin. It never writes `auth.users` with SQL. Do not run it unless the claim is actually missing; the current claim is already true. The separate Edge Function allowlist must also contain the same UUID.
2. Employee identity provisioning is through the Platform Owner-only `erp-hr-onboard-employee` action in `dlice-orders`. It creates the Auth identity, validates password exposure, uses an idempotency key, then calls `hr_onboard_employee_atomic`. The SQL transaction verifies the Owner, tenant, active branch, job-position/branch compatibility, Auth email confirmation, username and Auth idempotency metadata; it creates the branch-worker profile, tenant membership, branch assignment, HR employee record, lifecycle hire event, and audit row atomically.
3. Use the actual employee email and confirmed identity. Enter the temporary password only in the authenticated Owner workflow; never paste passwords or real staff credentials into chat, GitHub issues, PRs, or SQL.
4. For Finance Controller, select the active `finance_controller` position and the tenant's active `DLC-HQ` branch. The HR atomic RPC derives membership role `finance` and the position's Finance/Reports/Audit permissions. Then complete the Owner-only `admin-set-tenant-finance-access` action, which revalidates the active Finance membership, profile, and exactly one active Finance Controller assignment at DLC-HQ.
5. For Cashier, use the active `cashier` position and the actual POS branch. HR onboarding derives membership role `cashier` and POS permissions. Do not grant Finance permissions to a Cashier.
6. For an already-existing Auth user who is already a confirmed employee identity, use the specific Owner-only provisioning path designed for that role; do not adopt an account based on matching email alone. All assignments are through `erp-save-assignment` or the atomic HR onboarding workflow and are audited.

## What blocks execution
- No employee email, username, display name, employee number, hire date, target branch, or selected job-position identity was supplied in this task. These are business identity records and must not be fabricated.
- The Owner UI session is not available to this execution environment. GitHub connector tools can inspect and rerun workflows but cannot dispatch the protected `workflow_dispatch` Owner Auth repair or perform an authenticated Owner browser session.
- Do not create test employees or Finance/Cashier assignments merely to make acceptance pass. Use explicitly designated staging test identities and actual Owner approval.

## Supabase Admin default ACL — platform-owner action required
Live staging shows:
- `postgres` is not superuser and is not a member of `supabase_admin`.
- `supabase_admin` is a superuser role.
- `postgres`-owned public defaults are handled by the Admin/Security migration in PR #285.
- `supabase_admin` still has default grants to `anon` and `authenticated` for future tables, sequences, and function execution.
- No current public relation is owned by `supabase_admin`; this is a future-object default-privilege risk, not evidence that current application tables are owned by that role.

PostgreSQL requires the caller of `ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin` to be a member of that role (or a superuser). The connected `postgres` role has neither authority. Do not try `SET ROLE supabase_admin`, grant yourself membership, or create a privileged definer workaround.

The following statements are the narrowly scoped remediation for an authorized Supabase platform administrator to execute as `supabase_admin` (or an equivalent platform-admin process), after confirming the project's supported ownership policy:

```sql
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;
```

After the platform-admin action, re-query `pg_default_acl` and create disposable objects owned by the relevant role to prove the resulting ACLs. Do not mark this remediation complete based only on the SQL being submitted.

## Acceptance
- Verify Owner login against both Auth boolean and server UUID allowlist.
- Provision designated Finance Controller and Cashier identities through Owner HR onboarding.
- Verify one active Finance Controller assignment at DLC-HQ and one active Cashier assignment at the selected POS branch; reconcile membership, profile, assignment, and HR employee records.
- Populate tenant COA and create an explicitly approved OPEN fiscal period; no synthetic account or period values.
- Complete independent settlement E2E and transaction/ledger reconciliation.
- Keep P01-P09 and both release gates closed until their own required evidence passes.
