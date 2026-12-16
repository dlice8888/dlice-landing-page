# Canonical Domain 15 — default table/sequence ACL migration

## Ownership
- Canonical domain: 15 — Admin & Access Control.
- Canonical owner issue: #336.
- Canonical owner PR: #347 (rebased cleanly from current Staging HEAD).
- Superseded owner candidate: #343; its crosswalk/manifests were based on the pre-Finance Staging SHA and are not merged.

## Source disposition
- PR #215: `20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql`, blob `6ad7d91128f28b526c5d786626af643101526890`.
- PR #285: `20261212210000_admin_revoke_public_default_table_sequence_privileges.sql`, blob `455002d798836ea6c1711e82e048cbe873086b0b`.
- PR #343: `20261216110000_admin_default_table_sequence_acl_hardening.sql`, blob `874f366c23f9769795d9d160323c2a0cd664b24c`.

After removing comments, transaction wrappers and whitespace/case differences, all three sources contain the same two executable statements: revoke postgres-owned public-schema default TABLE and SEQUENCE privileges from PUBLIC, anon and authenticated. This is a single behavior and must have one executable migration source.

## Canonical executable source
`supabase/migrations/20261216110000_admin_default_table_sequence_acl_hardening.sql`

The source is forward-only and changes DEFAULT privileges only. It does not alter grants on existing tables or sequences. It preserves service_role defaults.

## Acceptance
- Four pgTAP assertions: deny client-role default TABLE privileges; deny client-role default SEQUENCE privileges; preserve service_role TABLE defaults; preserve service_role SEQUENCE defaults.
- Exact-head CI and disposable full migration replay required before merge.
- Staging currently has not applied migration version `20261216110000`.
- Do not apply #215/#285 source versions independently and do not edit migration history.
