# Staging migration source/history reconciliation — phase 2

**Staging project:** `higoadrzxnhzbbwhdbmh`  
**Integrated base:** `2c573caf825c255faba1100a3d0d723363e8771a`  
**Scope:** repository migration source only; no database schema or migration-history mutation.

## Source-of-truth procedure

For every version below, the canonical SQL body is copied from the corresponding `statements[1]` entry in the already-applied `supabase_migrations.schema_migrations` row. The repository file prefix is the exact applied `version`; the suffix preserves the recorded migration `name`. This repairs provenance without replaying or modifying applied migrations.

| Applied version | Recorded name | Canonical source |
|---|---|---|
| 20261129104739 | 20261128102000_executive_approval_center | 20261129104739_20261128102000_executive_approval_center.sql |
| 20261129104905 | 20261128101500_executive_sales_monitor | 20261129104905_20261128101500_executive_sales_monitor.sql |
| 20261129104908 | 20261128103000_pos_shift_cash_workflow | 20261129104908_20261128103000_pos_shift_cash_workflow.sql |
| 20261129104911 | 20261128103500_order_state_transition_atomic | 20261129104911_20261128103500_order_state_transition_atomic.sql |
| 20261129104914 | 20261128104000_pos_sale_fulfillment_types | 20261129104914_20261128104000_pos_sale_fulfillment_types.sql |
| 20261129104916 | 20261129050000_menu_recipe_workflows | 20261129104916_20261129050000_menu_recipe_workflows.sql |
| 20261129104919 | 20261129051000_kitchen_production_workflows | 20261129104919_20261129051000_kitchen_production_workflows.sql |
| 20261129163650 | pos_manual_approval_atomic_tender_finalize | 20261129163650_pos_manual_approval_atomic_tender_finalize.sql |
| 20261129172425 | 20261130102000_pos_cash_tender_receipt_finance_finalization | 20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql |
| 20261129172429 | 20261130102500_kds_ticket_item_tenant_scope | 20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql |
| 20261129172431 | 20261130103000_admin_profile_audited_security_definer_owner_guard | 20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql |
| 20261129172434 | 20261130110000_tenant_invite_auth_lookup_security_definer | 20261129172434_20261130110000_tenant_invite_auth_lookup_security_definer.sql |
| 20261129190914 | crm_customer_segmentation_atomic | 20261129190914_crm_customer_segmentation_atomic.sql |
| 20261129191152 | pos_midtrans_snap_v4_redirect_allowlist | 20261129191152_pos_midtrans_snap_v4_redirect_allowlist.sql |
| 20261203130700 | pos_cash_tender_allocation_forward_fix | 20261203130700_pos_cash_tender_allocation_forward_fix.sql |
| 20261203130729 | tenant_cashier_membership_access_atomic | 20261203130729_tenant_cashier_membership_access_atomic.sql |
| 20261203130840 | pos_cash_reconciliation_idempotency_close_gate | 20261203130840_pos_cash_reconciliation_idempotency_close_gate.sql |
| 20261203140622 | pos_sale_tenant_recipe_bom_consumption | 20261203140622_pos_sale_tenant_recipe_bom_consumption.sql |
| 20261203140629 | pos_cash_preallocated_tender_finalization | 20261203140629_pos_cash_preallocated_tender_finalization.sql |
| 20261208144511 | public_checkout_owner_price_snapshot | 20261208144511_public_checkout_owner_price_snapshot.sql |

## Preserved candidates and duplicates

The 19 superseded filename candidates are preserved byte-for-byte under `docs/migration-source-archive/20261208/` and removed from the active migration directory so they cannot be interpreted as unapplied migrations. Seven of the 16 single-source mappings had SQL bodies that differed from the database ledger; those canonical files use the applied ledger bodies, not the divergent candidate contents. Nine single-source mappings were re-versioned without changing their SQL body. Three duplicate applied pairs (cash tender/receipt/Finance, KDS tenant scope, Admin profile guard) remain represented by their distinct applied versions with identical SQL. The second public-checkout history row (20261208144511) was verified byte-identical to 20261208144423 and receives the same canonical SQL body.

## Pending migrations

These two source files intentionally remain outside applied history and are not applied by this reconciliation:

- `20261129133000_pos_single_cash_tender_allocation.sql`
- `20261205150000_audited_branch_manager_sales_admin_activation.sql`

## Safety and acceptance

- No INSERT, UPDATE, or DELETE is performed against `supabase_migrations.schema_migrations`.
- No applied migration is re-executed on staging.
- No production project is accessed or changed.
- The 13 Finished Goods FK indexes and no-direct-client-privilege posture on recipe/production tables are separately verified against staging.
- A complete disposable Supabase migration replay and required CI checks on the final PR head are mandatory before merge.
- Public tenant routing and tenant-isolation release gates remain closed until their authenticated runtime tests pass.
