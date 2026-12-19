# HR employee scoped-permissions migration — Staging

## Applied change

- Project: `higoadrzxnhzbbwhdbmh` (Staging only).
- Applied version recorded by Supabase: `20261219034616`.
- Migration name: `hr_employee_scoped_permissions_only`.
- Source SQL content: `CREATE OR REPLACE FUNCTION public.hr_onboard_employee_atomic(...)` only; no employee data was modified by the migration.
- The source file is being renamed to `supabase/migrations/20261219034616_hr_employee_scoped_permissions_only.sql` so repository provenance matches the applied history. The old un-applied filename `20261219191000_hr_employee_scoped_permissions_only.sql` is removed from the candidate branch.

## Security behavior

- Branch employees retain an empty global `admin_profiles.permissions` array.
- Effective permissions are stored on the tenant membership from the selected job position.
- The onboarding RPC is not `SECURITY DEFINER`.
- EXECUTE is denied to `anon` and `authenticated`; only `service_role` can execute the trusted onboarding RPC.
- The RPC independently validates an active platform Owner, tenant/branch scope, active job position, confirmed Auth identity, and idempotency.

## Post-apply Staging checks

- Applied migration rows: 165.
- Active HR employee records: 1.
- Employee is linked to Auth user, job position, and primary branch: 1/1.
- Employee membership permissions match job-position defaults: 1/1.
- Global profile permissions empty: 0/1. The existing employee profile still has non-empty global permissions; this is a pre-existing record and was not mutated by the migration. New onboarding calls now set global permissions to an empty array.

## Release posture

This migration does not prove full workforce E6. It hardens future onboarding. Tenant isolation and public routing release gates remain closed. Production was not changed.
