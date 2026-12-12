# Admin/Security default ACL hardening — 12 December 2026

## Scope
Migration `20261212210000_admin_revoke_public_default_table_sequence_privileges.sql` revokes default privileges for `PUBLIC`, `anon`, and `authenticated` on future tables and sequences created by role `postgres` in schema `public`.

## Non-goals and safety
- Existing table and sequence grants are not modified.
- No `schema_migrations` rows are inserted, edited, or deleted by hand.
- No staging or production migration is applied by this PR.
- Existing RLS policies and object-level grants remain unchanged.

## Acceptance
- Disposable Supabase migration replay and pgTAP assertions for table and sequence defaults.
- Exact-head quality and security contracts.
- Verify only schema-scoped defaults for owner `postgres` are affected; inspect global defaults and other owner roles separately.
- Staging apply requires a separate approved window after exact source/history parity and P01–P09 acceptance.

## Current staging baseline
Read-only inspection on 12 December 2026: 141 applied migration rows, latest version `20261212070155`; 22 default ACL entries on public tables/sequences grant client-role privileges. This candidate uses a new forward timestamp and does not alter the live database.

## Additional platform-owned default ACL finding

A follow-up read-only inventory found a second set of default ACLs on schema `public` owned by `supabase_admin`, in addition to the 22 client-grantee privilege entries owned by `postgres`. The connected migration role `postgres` is not a member of `supabase_admin` and is not a superuser, while `supabase_admin` is a superuser. This migration deliberately does not attempt to alter another role's defaults without authority.

The candidate pgTAP checks and SQL therefore cover only the `postgres`-owned public defaults. The `supabase_admin`-owned defaults are a separate platform-owner remediation/acceptance blocker; do not claim that all public default ACL grants are eliminated until this is handled through an authorized role/administrative path and verified read-only. Existing-object grants remain untouched.
