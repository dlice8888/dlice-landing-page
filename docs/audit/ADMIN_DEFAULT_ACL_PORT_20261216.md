# Admin & Access Control — default table/sequence ACL port (16 Dec 2026)

## Source and conflict disposition
- PR #215 source migration: `20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql`.
- PR #285 source migration: `20261212210000_admin_revoke_public_default_table_sequence_privileges.sql`.
- Both migrations revoke default table and sequence privileges from PUBLIC, anon and authenticated for postgres-created objects in public schema. Their SQL differs in comments/casing/transaction wrapper, not intended policy.
- Canonical owner is Domain 15, issue #336. Port exactly once as forward-only migration `20261216110000_admin_default_table_sequence_acl_hardening.sql`.
- Neither source version is in the current Staging applied history (157 versions, latest `20261215190335`). No old migration version is rewritten or manually inserted into migration history.
- #215's four-assertion test is stronger than #285's two-assertion test because it also verifies service_role table/sequence default grants remain. This owner port keeps all four assertions.

## Live Staging precondition evidence (read-only)
Before this migration, Staging's `pg_default_acl` showed:
- Table defaults: postgres and service_role only; no PUBLIC/anon/authenticated table ACL.
- Sequence defaults: anon and authenticated retained SELECT/UPDATE/USAGE, alongside postgres and service_role.
Therefore the migration has a concrete security effect on future postgres-owned sequences, while leaving existing object grants untouched.

## Safety and acceptance
- Migration affects DEFAULT privileges only; it does not revoke privileges on existing relations.
- Service_role defaults are preserved and explicitly asserted by pgTAP.
- Required before merge: exact-head quality CI, disposable full migration replay, independent review, and applicable authenticated P01–P09 / P15 security probes. No Staging migration is applied by this PR.
- This is a candidate only; do not mark Domain 15 DONE until E6 and ACL runtime evidence are reconciled.
