# Staging migration provenance reconciliation

**Date:** 2026-12-08  
**Project:** `higoadrzxnhzbbwhdbmh` (staging only)

The Supabase migration connector records its own timestamped migration versions. The canonical SQL files below are exact copies of the statement bodies stored in `supabase_migrations.schema_migrations`, so repository source now matches the already-applied staging history.

| Applied version | Applied name | Canonical source |
|---|---|---|
| `20261208140055` | `finished_goods_foreign_key_indexes` | `supabase/migrations/20261208140055_finished_goods_foreign_key_indexes.sql` |
| `20261208141147` | `customer_price_policy_quantity_tiers` | `supabase/migrations/20261208141147_customer_price_policy_quantity_tiers.sql` |
| `20261208141158` | `reseller_h2_cutoff_guard` | `supabase/migrations/20261208141158_reseller_h2_cutoff_guard.sql` |
| `20261208141428` | `reseller_sales_order_aggregate` | `supabase/migrations/20261208141428_reseller_sales_order_aggregate.sql` |
| `20261208141450` | `reseller_sales_order_aggregate` | `supabase/migrations/20261208141450_reseller_sales_order_aggregate.sql` |
| `20261208144423` | `public_checkout_owner_price_snapshot` | `supabase/migrations/20261208144423_public_checkout_owner_price_snapshot.sql` |

The two reseller aggregate entries are duplicate applied history rows with identical SQL. Both are preserved as separate canonical source versions; their DDL uses idempotent create/replace and drop/recreate guards. The original PR source files are preserved byte-for-byte under `docs/migration-source-archive/` and removed from the active migration directory so future `supabase db push` uses the versions actually recorded as applied.

**No rows in `supabase_migrations.schema_migrations` were inserted, updated, or deleted by this reconciliation.** The database remains the source of truth for applied history. Production was not accessed or changed.
