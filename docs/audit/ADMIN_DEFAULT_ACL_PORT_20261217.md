# Canonical Domain 15 — default table/sequence ACL migration

## Ownership and disposition
- Canonical domain: 15 — Admin & Access Control.
- Canonical owner issue: #336.
- Canonical owner PR: #348 (merged to `staging`).
- Superseded candidates: #343 and #347 (closed unmerged).
- PR #343 was a stale candidate; #347 was the clean current-Staging successor; #348 is the merged canonical owner. Do not reopen or merge #343/#347.

## Source disposition
- PR #215: `20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql`, blob `6ad7d91128f28b526c5d786626af643101526890`.
- PR #285: `20261212210000_admin_revoke_public_default_table_sequence_privileges.sql`, blob `455002d798836ea6c1711e82e048cbe873086b0b`.
- PR #343 candidate: `20261216110000_admin_default_table_sequence_acl_hardening.sql`, blob `874f366c23f9769795d9d160323c2a0cd664b24c`.

After removing comments, transaction wrappers, whitespace and case differences, all three sources contain the same two executable statements: revoke postgres-owned public-schema default TABLE and SEQUENCE privileges from PUBLIC, anon and authenticated. This is one behavior and has one canonical executable migration source.

## Canonical executable source and live application
- Repository path: `supabase/migrations/20261216193020_admin_default_table_sequence_acl_hardening.sql`.
- Blob SHA: `874f366c23f9769795d9d160323c2a0cd664b24c`.
- Staging migration history: version `20261216193020`, recorded name `20261216110000_admin_default_table_sequence_acl_hardening` (verified by live Supabase migration listing).
- The migration is forward-only and changes DEFAULT privileges only. It does not alter grants on existing tables or sequences. It preserves service_role defaults.

## Port and verification
- Canonical source and four pgTAP assertions were ported by #348.
- #348 merge commit: `3bb7f4f0e3616b6cafdd9b01fa222b2297524f7b`.
- Exact-commit quality checks: run `49885138672`, SUCCESS.
- Exact-commit disposable PostgreSQL migration replay: run `49885138714`, SUCCESS.
- Assertions cover client-role default TABLE/SEQUENCE denial and preservation of service_role TABLE/SEQUENCE defaults.

## Remaining acceptance
- Inspect effective ACLs after application and run authenticated tenant/branch negative probes plus P01–P09; contract/replay success is not runtime isolation proof.
- Do not apply #215/#285 source versions independently and do not edit migration history.
