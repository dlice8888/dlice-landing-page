# Staging test identities — role-based model

Use only these identities; account identity follows the workflow or job function and is not derived from tenant naming.

| Identity | Scope |
|---|---|
| `STAGING_OWNER` | Platform Owner / HQ |
| `STAGING_RESELLER` | Reseller customer channel; not an employee job position |
| `STAGING_BRANCH_MANAGER` | Assigned branch(es), Branch Manager membership and job assignment |
| `STAGING_CASHIER` | Assigned POS branch, Cashier permissions only |
| `STAGING_FINANCE` | Finance Controller scope only |
| `STAGING_IT` | Technical verification only; no admin profile, no tenant membership, no branch assignment, no operational permissions |

Create disposable identities through the approved staging Owner workflow. Never insert directly into `auth.users`, reuse real staff credentials, or commit passwords/JWTs. Keep credentials in a password manager and IDs only in the protected GitHub `staging` environment.

Required ID secrets:
- `STAGING_OWNER_USER_ID`
- `STAGING_RESELLER_USER_ID`
- `STAGING_BRANCH_MANAGER_USER_ID`
- `STAGING_CASHIER_USER_ID`
- `STAGING_FINANCE_USER_ID`
- `STAGING_IT_USER_ID`

Also configure `STAGING_SUPABASE_URL`, `STAGING_SUPABASE_PUBLIC_KEY`, `STAGING_SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_ACCESS_TOKEN` in the protected staging environment. Never paste secret values into chat, source, issues, or logs.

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
