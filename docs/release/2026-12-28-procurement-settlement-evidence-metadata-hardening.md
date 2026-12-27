# Procurement settlement evidence metadata hardening — 2026-12-28

## Scope

This change hardens the verified supplier-settlement evidence path. It does not introduce a new payment provider integration and does not convert manual bank-statement verification into automated provider confirmation.

## Correctness changes

- The Edge request guard accepts only 1–15 decimal digits for `confirmed_amount_idr`; it no longer matches a literal backslash-plus-`d`.
- The evidence object metadata CHECK requires a non-null MIME type and non-null byte size whenever the tenant/branch-scoped object path is present.
- The pgTAP suite asserts that the database constraint enforces the complete object metadata tuple.
- The Node source contract asserts the exact amount guard and both NOT NULL clauses.

## Migration provenance and release status

- Forward migration: `20261228120000_procurement_supplier_settlement_verified_evidence.sql`.
- This migration is source-only pending in current Staging. Current read-only inventory is 185 source versions, 180 remote applied, five exact pending versions, and zero remote-only versions.
- No migration history repair, hosted `supabase db push`, Storage object write, payment transaction, Auth identity mutation or Edge deployment is performed by this PR.
- The redundant ACL pin candidate `20261228190000` remains archived and excluded from the executable migration set.

## Acceptance

- Static source contract and Deno byte-validation tests must pass on the exact PR head.
- PostgreSQL 17 backup/restore and 150-branch read-only concurrency preflight are required.
- Full disposable migration replay must pass.
- Hosted application remains blocked until separate explicit Staging approval and the master workflow's exact-set preflights succeed.
- Production remains untouched.
