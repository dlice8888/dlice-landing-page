# Finance historical Cash approval gate — source restoration

## Purpose
Restore the repository source for a Finance-owned historical Cash approval gate that is already applied to the D'Lice staging database. This change restores provenance only; it does not introduce a new database operation.

## Migration identity
- Staging project: `higoadrzxnhzbbwhdbmh`
- Frozen staging branch baseline: `6abb78ef2a6dc88a01280eabead9db81ad66bc66`
- Recorded migration version: `20261212063333`
- Recorded migration name: `20261211220300_pos_historical_cash_finance_approval_gate`
- Restored source path: `supabase/migrations/20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql`
- Source blob: `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da`, byte-identical to the Finance-owned PR #216 source.

## Safety and acceptance
- Do not replay or re-apply this version; it is already present in staging migration history.
- Do not edit `schema_migrations` directly.
- No staging or production database mutation is part of this PR.
- Verify that the exact version is treated as applied by migration tooling.
- Keep historical tender backfill separately gated by Finance Controller approval, an authorized OPEN fiscal period, and explicit staging mutation authorization.
- Production remains audit-only; release gates remain false until P01–P09 and E6 acceptance pass.

Exact provenance check: the restored source file is byte-for-byte equal to `supabase_migrations.schema_migrations.statements[1]` for applied version `20261212063333`; both are 34,165 bytes with MD5 `c4108dc5392428a7150fada952b63655`. This was a read-only comparison; the migration was not re-applied.
