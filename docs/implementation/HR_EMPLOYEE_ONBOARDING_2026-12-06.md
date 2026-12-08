# HR Employee Onboarding — 2026-12-06

## Purpose
Add a governed, atomic database provisioning step for a new branch employee whose Auth identity has already been created and email-confirmed by Supabase Auth Admin.

## Command path
1. Platform Owner selects an active branch and a non-head-office job position in the HR UI.
2. The authenticated `dlice-orders` Edge action verifies the Platform Owner identity, branch scope, input format, password breach check and onboarding rate limit.
3. Supabase Auth Admin creates the Auth identity using the real staff email and a user-metadata username/display name. No `app_metadata` authorization flag is written.
4. `hr_onboard_employee_atomic` performs all database-side writes in one transaction: branch-worker admin profile, tenant membership, branch assignment, employee record, append-only hire event and audit log.
5. Membership role and permissions are derived from the selected active job position; the browser cannot submit a permission array.
6. A PostgreSQL SQLSTATE failure rolls back the RPC and permits cleanup of the newly created Auth identity. An ambiguous transport failure preserves the Auth identity for manual reconciliation rather than risking deletion after a possibly committed RPC.

## Security and lifecycle rules
- The database RPC is service-role-only and independently checks the active Platform Owner profile plus JSON boolean `app_metadata.platform_owner=true`.
- The actor cannot onboard themselves.
- The target Auth user must exist and have a confirmed email; its user-metadata username must match the requested operational username.
- The tenant and branch must be active and tenant-matched.
- Head-office positions and the Owner position cannot be assigned through this branch onboarding path.
- Membership role is mapped from the position code; position default permissions are validated against the supported permission vocabulary and stored tenant-scoped.
- Existing tenant owner/admin memberships, conflicting membership/assignment state, duplicate employee identity, and idempotency payload collisions fail closed.
- No direct Auth metadata update, global Auth disable, staging data seed, or production action is included.

## Existing lifecycle governance retained
The existing `hr_apply_employee_lifecycle_event` remains the source of truth for transfer, position change, approved leave start/end, offboarding request, termination and reactivation. It requires an independent actor for transfer/position changes/offboarding/termination/reactivation; termination requires an approver different from the offboarding requester, blocks pending timesheets and open leave, revokes only the selected tenant membership and branch assignments, and never disables global Auth. Reactivation requires the Auth profile to be active and the selected tenant membership to be revoked.

## Validation
- `supabase/tests/hr_employee_onboarding.test.sql` checks the onboarding RPC ACL, SECURITY INVOKER mode, Platform Owner and Auth checks, tenant/branch/job scope, role mapping, atomic persistence targets, audit, idempotency and Auth metadata non-mutation.
- `tests/contracts/hr-employee-onboarding.test.mjs` checks the Edge action, UI wiring, no caller-supplied permissions, and lifecycle separation-of-duties contracts.
- The existing HR lifecycle SQL contract tests cover hire, transfer, leave, termination and reactivation preconditions.

## Rollout gates
This is repository code only. Do not apply the migration to staging until the complete disposable migration replay passes at the exact PR head and migration provenance gates are resolved. Do not deploy the Edge function or enable broader HR access while `TENANT_ISOLATION_RELEASED=false`. Authenticated staging E2E is still required for hire, transfer, leave, termination and reactivation; no employee or account fixtures are seeded by this PR.
