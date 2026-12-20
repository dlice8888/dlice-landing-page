# Staging migration source/history parity — 20 December 2026

## Scope and target

- Repository: `dlice8888/dlice-landing-page`
- Target branch: `staging`
- Base commit: `1de7a77b5cbc28517f13dd6a5c6c07931088e923`
- Supabase project: `higoadrzxnhzbbwhdbmh`
- This is a source-filename and provenance correction only. It does not apply migrations, alter the Supabase history table, change schema/data, deploy Edge Functions, or touch Production.

## Current inventory before correction

A fresh GitHub directory listing and Supabase migration ledger query returned:

| Measure | Count |
|---|---:|
| Active SQL source files | 167 |
| Applied migration history rows | 168 |
| Exact version-prefix matches | 165 |
| Source filenames without an applied version | 2 |
| Applied version rows without an exact source filename | 3 |

The apparent two pending source files are not new DDL. Their complete SQL contents were compared directly with `supabase_migrations.schema_migrations.statements[1]` for the applied rows and matched exactly:

| Existing source filename | Applied version | Applied history name | SQL body equality |
|---|---|---|---|
| `20261219192000_pos_owner_price_policy_snapshot.sql` | `20261219190557` | `pos_owner_price_policy_snapshot` | Exact |
| `20261219193000_reseller_catalog_owner_mapping.sql` | `20261219190606` | `reseller_catalog_owner_mapping` | Exact |
| `20261219193000_reseller_catalog_owner_mapping.sql` | `20261219190649` | `reseller_catalog_owner_mapping` | Exact |

The two reseller history rows contain the same SQL body. Both applied version records are preserved as separate migration versions; neither is deleted or rewritten.

## Canonical source correction

The active `supabase/migrations/` directory now carries the three exact applied version filenames:

- `20261219190557_pos_owner_price_policy_snapshot.sql`
- `20261219190606_reseller_catalog_owner_mapping.sql`
- `20261219190649_reseller_catalog_owner_mapping.sql`

The two later candidate filenames are removed from the executable migration directory and preserved byte-for-byte under `docs/migration-source-archive/20261220/`.

Expected post-change inventory: 168 active SQL source files / 168 applied history rows, with exact version-prefix parity and the duplicate reseller SQL body intentionally represented by both applied versions.

## Replay and rollout controls

- The repository's disposable migration replay must execute all active migration files and all pgTAP tests on this PR's exact head.
- The migration-source parity contract verifies the three canonical files, archived candidate bytes, absence of candidate timestamps from the executable directory, and exact duplicate reseller source equality.
- No hosted Staging migration is to be applied: these three versions are already in the Staging history.
- Production remains audit-only.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged.

## Important interpretation

This is not a new migration and must not be promoted through `supabase db push` as new DDL. The change aligns repository filenames to existing applied versions so future migration tooling does not attempt to apply the same SQL under later candidate timestamps.
