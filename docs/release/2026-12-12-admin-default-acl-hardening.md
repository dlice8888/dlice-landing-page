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
