# Staging migration source provenance repair — 2026-12-16

## Scope

This PR restores source files for nine migration versions that are already present in the Supabase Staging `schema_migrations` history. It is a source-control/provenance repair only. It does not apply DDL, alter migration history, backfill stock, create operational transactions, or change Production.

## Applied migration identity crosswalk

| Staging migration version | Source file | Domain |
|---|---|---|
| `20261215155325` | `20261215155325_inventory_warehouse_bin_stock_bucket_replenishment.sql` | Inventory & Warehouse |
| `20261215155327` | `20261215155327_inventory_stocktake_v2.sql` | Inventory & Warehouse |
| `20261215155329` | `20261215155329_inventory_uom_conversion_request_approval.sql` | Inventory & Warehouse |
| `20261215155331` | `20261215155331_inventory_bin_transfer_lifecycle.sql` | Inventory & Warehouse |
| `20261215155334` | `20261215155334_inventory_replenishment_request.sql` | Inventory & Warehouse |
| `20261215155336` | `20261215155336_finished_goods_inventory_v2_bridge.sql` | Inventory & Warehouse / Kitchen integration |
| `20261215155339` | `20261215155339_procurement_requisition_tenant_scope.sql` | Procurement & Supplier |
| `20261215155341` | `20261215155341_kitchen_ticket_production_batch_link.sql` | Kitchen & Production |
| `20261215155343` | `20261215155343_procurement_platform_owner_scope.sql` | Procurement & Supplier |

The first eight SQL blobs are byte-identical to candidate SQL in other PR branches that used different migration timestamps. The source identity that matches Staging is the `553xx` version above. The unique `55343` migration is preserved as its own applied source.

## Verification required before merge

1. Exact-head disposable Supabase migration replay completes successfully.
2. Migration-source coverage test confirms every applied version has exactly one executable source file and no un-applied duplicate version is introduced.
3. ACL/RLS and domain contract tests pass with zero required skipped or blocked tests.
4. Read-only Staging acceptance remains green and both tenant isolation/public routing release gates remain closed.
5. After merge, `supabase migration list` must show no new migration application for these nine versions; Staging schema/data checksums and row counts must remain unchanged.

## Safety invariants

- Never edit `supabase_migrations.schema_migrations` manually.
- Do not reapply these migrations to Staging; they are already applied.
- No production mutation.
- No opening-stock backfill or operational test transaction is included.
- Inventory raw materials, WIP/production, and Finished Goods remain separate ledgers; sales must not consume raw material.
