# Tenant account resolver EXECUTE ACL pin — 15 December 2026

## Scope
Forward migration: `20261215190335_pin_tenant_account_resolver_execute_acl.sql`.

The migration explicitly removes function EXECUTE from `PUBLIC` and `anon` for
`public.pos_resolve_tenant_account_type(uuid)`, then grants EXECUTE to
`authenticated` only. The resolver remains available to authenticated callers
and retains its in-function identity, active tenant-membership, and
platform-owner checks.

## Security contract
- Anonymous callers must not execute this resolver.
- Authenticated callers may execute it; authorization is enforced inside the function.
- This change does not grant access to any other RPC, table, sequence, or schema.
- No RLS policy, tenant boundary, release flag, or production configuration is changed.

## Validation
- Disposable Supabase migration replay: PASS on commit
  `b9c945cd4bdcba49bd77264e519d5cf69688f00a`.
- Feature acceptance and Midtrans provider contracts: PASS.
- Kitchen KDS offline contract: PASS.
- Quality checks and CRM disposable replay: pending/failing investigation at time of writing.
- No authenticated browser E2E, P01–P09 full acceptance, or E6 transaction reconciliation is claimed.

## Rollout and rollback
The migration was applied to Staging as version `20261215190335`; read-only ACL verification confirms anon denied, authenticated allowed and service_role denied. This source-only provenance rename does not reapply DDL. Any further rollout beyond Staging requires
exact-head checks, migration-history/source parity, and P01–P09 review.
Do not apply to Production as part of this change.

If rollback is required, use a reviewed forward migration restoring the prior
function ACL only after security review. Do not edit `schema_migrations`
manually and do not re-grant EXECUTE to `PUBLIC` or `anon`.
