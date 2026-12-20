# Staging Migration History Reconciliation — 20 December 2026

## Scope and safety

- Target: Supabase Staging project `higoadrzxnhzbbwhdbmh` only.
- Production remains audit-only.
- This change does not modify business rows, customer pricing, reseller mappings, Auth users, or payment records.
- The two source-only migration versions are being made safe to register on the current Staging schema, which already contains their exact functional objects.

## Exact inventory at Staging HEAD `656386dd536d42a11c91249671a96b11099450e2`

| Measure | Count |
|---|---:|
| Source migration files | 167 |
| Applied migration history records | 168 |
| Source versions present in applied history | 165 |
| Source-only versions | 2 |
| Applied history versions with no source file | 3 |

Source-only versions:
- `20261219192000_pos_owner_price_policy_snapshot`
- `20261219193000_reseller_catalog_owner_mapping`

Applied history versions without matching source files:
- `20261219190557` — `pos_owner_price_policy_snapshot`
- `20261219190606` — `reseller_catalog_owner_mapping`
- `20261219190649` — `reseller_catalog_owner_mapping`

The three applied-only records are retained as historical evidence. They are not deleted or rewritten. Their exact original SQL bodies are not available in the current source tree, so this report does not claim body-level equivalence for those historical records.

## Live schema preflight

Read-only checks against Staging verified:

- All seven POS sale-item price snapshot columns exist.
- Both POS price constraints exist: the policy FK with `ON DELETE RESTRICT`, and the complete-snapshot check.
- The immutable price-snapshot trigger exists.
- The trigger function exists and its source body matches the canonical source migration after PostgreSQL formatting normalization.
- `erp_create_pos_sale`, `erp_get_pos_receipt`, and `dlice_map_reseller_order_catalog_atomic` match their canonical source definitions after PostgreSQL formatting normalization.
- POS sale and reseller catalog RPCs are executable by `service_role`, not by `anon` or `authenticated`.
- The trigger guard function is not directly executable by application roles.

## Migration safety adjustment

The POS price-snapshot migration previously attempted to add two constraints unconditionally. That would fail on Staging because the constraints already exist. The migration now checks for each named constraint before adding it. On a clean disposable database, both constraints are created; on the current Staging schema, they are retained without duplication.

The reseller catalog migration uses `CREATE OR REPLACE FUNCTION` and explicit REVOKE/GRANT statements, which are safe to replay against the already-verified function and ACL state.

## Required validation before hosted Staging apply

1. Exact-HEAD disposable Supabase migration replay.
2. Full `supabase test db`, including `pos_price_policy_snapshot.test.sql` and `reseller_catalog_owner_mapping.test.sql`.
3. Verify the resulting schema, constraints, trigger, function definitions, and ACLs.
4. Merge this PR to Staging.
5. Apply the two canonical versions to hosted Staging in timestamp order, then re-read migration history and the same schema/ACL checks.

No hosted Staging migration is authorized until the disposable replay and pgTAP results are successful. No Production migration is permitted.
