# Migration provenance and schema reconciliation — 2026-12-03

## Scope and safety

Read-only inventory of GitHub `staging` source files and Supabase staging migration history for project `higoadrzxnhzbbwhdbmh`.
No migration was applied, repaired, deleted, renamed, bulk-applied, or marked as applied by this audit.
Production was not accessed or mutated.

Inventory sources:
- GitHub repository: `dlice8888/dlice-landing-page`, branch `staging`, tree commit `df0aa3a9e6131f1599f00c60b21de6596c37ebc4`
- Supabase project: `higoadrzxnhzbbwhdbmh`, `list_migrations` inventory captured 2026-12-03
- GitHub tree filter: `supabase/migrations/*.sql`
- Supabase applied history: migration inventory returned from Supabase project

## Count reconciliation

| Category | Count |
|---|---:|
| GitHub migration source files | 82 |
| Supabase applied migration records | 111 |
| Exact version matches (source filename prefix = applied version) | 73 |
| Source files matched by migration name/suffix to an applied record with a different version | 8 |
| Source files with no version or name/suffix match | 1 |
| Applied records with no version or name/suffix match | 30 |
| Version-only unmatched records as initially reported (source-only + DB-only) | 47 |

The initial 47 unpaired version records reconcile as:
- 8 source/applied pairs with matching migration name/suffix but different recorded versions (version drift);
- 1 source-only file(s) with no matching applied version or migration name;
- 30 database-only applied record(s) with no matching source version or migration name.

The 8 name/suffix matches are provenance candidates, not proof that the SQL bytes or resulting schema are equivalent. The 30 database-only records require historical source recovery or object-level attribution. No migration history row was modified.

## Exact version matches (73)

- `20261017183506` — `20261017183506_initial_dlice_ordering_schema.sql`
- `20261017183509` — `20261017183509_index_ordering_foreign_keys.sql`
- `20261017183535` — `20261017183535_atomic_checkout_and_private_payment_proofs.sql`
- `20261017183537` — `20261017183537_seed_dlice_catalog.sql`
- `20261017183540` — `20261017183540_admin_role_permissions.sql`
- `20261017183542` — `20261017183542_product_catalog_storage.sql`
- `20261017184921` — `20261017184921_admin_username_accounts.sql`
- `20261017205317` — `20261017205317_receipt_payment_notification_gates.sql`
- `20261017205718` — `20261017205718_payment_assets_and_settings_seed.sql`
- `20261019183939` — `20261019183939_add_free_rate_limiting.sql`
- `20261019184047` — `20261019184047_add_privacy_preserving_funnel_metrics.sql`
- `20261019185240` — `20261019185240_atomic_payment_verification.sql`
- `20261019185629` — `20261019185629_atomic_operational_status_changes.sql`
- `20261020160307` — `20261020160307_lock_internal_table_rls.sql`
- `20261020171825` — `20261020171825_safe_operational_retention_and_rpc_acl.sql`
- `20261020185740` — `20261020185740_align_product_copy_and_prices.sql`
- `20261020193327` — `20261020193327_multi_branch_pos_erp_foundation.sql`
- `20261020193920` — `20261020193920_index_erp_foreign_keys.sql`
- `20261020194817` — `20261020194817_order_fulfillment_production_finance_controls.sql`
- `20261020195004` — `20261020195004_atomic_purchase_receiving_and_production_consumption.sql`
- `20261020201601` — `20261020201601_branch_routed_online_checkout_capacity.sql`
- `20261020201654` — `20261020201654_finance_refund_settlement_and_period_guards.sql`
- `20261020201715` — `20261020201715_branch_capacity_on_order_edits.sql`
- `20261020201812` — `20261020201812_atomic_payment_settlement_matching.sql`
- `20261020202158` — `20261020202158_immutable_final_refund_records.sql`
- `20261020202449` — `20261020202449_settlement_match_only_paid_payments.sql`
- `20261020202805` — `20261020202805_refund_guard_all_updates.sql`
- `20261020202830` — `20261020202830_atomic_recipe_version_activation.sql`
- `20261020202841` — `20261020202841_deterministic_production_stock_lock_order.sql`
- `20261021150339` — `20261021150339_deny_direct_client_access_on_internal_tables.sql`
- `20261021151246` — `20261021151246_branch_timezone_checkout_cutoff.sql`
- `20261021151524` — `20261021151524_index_remaining_erp_foreign_keys.sql`
- `20261021182634` — `20261021182634_branch_operation_checklists.sql`
- `20261022124132` — `20261022124132_stock_transfers_and_counts.sql`
- `20261022130135` — `20261022130135_stock_transfer_approval_pick_reconcile.sql`
- `20261022140302` — `20261022140302_add_missing_fk_supporting_indexes.sql`
- `20261023003006` — `20261023003006_revoke_direct_client_access_stock_workflows.sql`
- `20261023160257` — `20261023160257_purchase_requisitions.sql`
- `20261023160440` — `20261023160440_purchase_requisition_conversion_index.sql`
- `20261023175347` — `20261023175347_kitchen_kds_idempotency_modifiers.sql`
- `20261023175514` — `20261023175514_tenant_branch_platform_foundation.sql`
- `20261023175946` — `20261023175946_tenant_branch_integrity_constraints.sql`
- `20261023180455` — `20261023180455_kds_pos_deferred_dispatch.sql`
- `20261025115812` — `20261025115812_fix_pos_idempotency_digest_schema.sql`
- `20261027112330` — `20261027112330_explicit_deny_policies_server_only_tables.sql`
- `20261027140145` — `20261027140145_revoke_client_execute_on_trigger_only_functions.sql`
- `20261118165519` — `20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql`
- `20261119155309` — `20261119155309_add_branch_worker_profile_role.sql`
- `20261119182606` — `20261119182606_revoke_default_public_function_execute.sql`
- `20261124121018` — `20261124121018_atomic_owner_and_tenant_bootstrap.sql`
- `20261124121026` — `20261124121026_command_center_summary.sql`
- `20261124121032` — `20261124121032_atomic_branch_checklist_audit.sql`
- `20261124121039` — `20261124121039_harden_owner_metadata_boolean.sql`
- `20261124121046` — `20261124121046_enforce_same_tenant_stock_transfers.sql`
- `20261124121053` — `20261124121053_atomic_admin_permission_audit.sql`
- `20261124121059` — `20261124121059_add_fk_covering_indexes.sql`
- `20261124121105` — `20261124121105_atomic_tenant_invite_lifecycle.sql`
- `20261124121111` — `20261124121111_remove_redundant_zero_scan_indexes.sql`
- `20261124121118` — `20261124121118_atomic_admin_profile_mutation_audit.sql`
- `20261124121124` — `20261124121124_atomic_branch_assignment_audit.sql`
- `20261124121515` — `20261124121515_index_branch_operation_checklist_updated_by.sql`
- `20261124134101` — `20261124134101_20261124193500_pos_checkout_lifecycle.sql`
- `20261124134222` — `20261124134222_pos_checkout_fk_supporting_indexes.sql`
- `20261128025950` — `20261128025950_20261126192455_crm_loyalty_financial_close.sql`
- `20261128030011` — `20261128030011_20261126192458_hr_workforce_payroll_finance.sql`
- `20261128030020` — `20261128030020_20261126192501_delivery_fulfillment_provider.sql`
- `20261128030021` — `20261128030021_20261126192504_franchise_expansion.sql`
- `20261128030024` — `20261128030024_20261126192506_procurement_supplier.sql`
- `20261128030026` — `20261128030026_20261126192509_bi_analytics.sql`
- `20261128030028` — `20261128030028_20261126192512_saas_tenant_billing.sql`
- `20261128030031` — `20261128030031_20261126192514_executive_command_center.sql`
- `20261128030033` — `20261128030033_20261128024514_branch_operations_persistence.sql`
- `20261128083515` — `20261128083515_revoke_service_role_receipt_trigger_execute.sql`

## Name/suffix-equivalent records with applied-version drift (8)

- Source `20261128101500_executive_sales_monitor.sql` → applied version `20261129104905`, recorded name `20261128101500_executive_sales_monitor`
- Source `20261128102000_executive_approval_center.sql` → applied version `20261129104739`, recorded name `20261128102000_executive_approval_center`
- Source `20261128103000_pos_shift_cash_workflow.sql` → applied version `20261129104908`, recorded name `20261128103000_pos_shift_cash_workflow`
- Source `20261128103500_order_state_transition_atomic.sql` → applied version `20261129104911`, recorded name `20261128103500_order_state_transition_atomic`
- Source `20261128104000_pos_sale_fulfillment_types.sql` → applied version `20261129104914`, recorded name `20261128104000_pos_sale_fulfillment_types`
- Source `20261129050000_menu_recipe_workflows.sql` → applied version `20261129104916`, recorded name `20261129050000_menu_recipe_workflows`
- Source `20261129051000_kitchen_production_workflows.sql` → applied version `20261129104919`, recorded name `20261129051000_kitchen_production_workflows`
- Source `20261130120000_crm_customer_segmentation_atomic.sql` → applied version `20261129190914`, recorded name `crm_customer_segmentation_atomic`

## Source-only, not yet attributable (1)

- `20261129133000_pos_single_cash_tender_allocation.sql`

## Applied-only, no current source version/name match (30)

- `20261129104922` — `20261129100000_order_management_workflows`
- `20261129104925` — `20261129153000_refund_request_atomic`
- `20261129144343` — `tenant_account_type_hq_authority`
- `20261129144700` — `tenant_account_type_actor_fk_index`
- `20261129145201` — `pos_payment_intent_midtrans_event_atomic`
- `20261129145243` — `pos_midtrans_event_guard_and_receipt_snapshot_fix`
- `20261129145439` — `pos_reseller_manual_approval_and_tender_atomic`
- `20261129145823` — `pos_midtrans_duplicate_success_guard`
- `20261129150019` — `pos_payment_ledger_fk_indexes`
- `20261129150426` — `pos_manual_proof_object_validation`
- `20261129150921` — `pos_midtrans_settlement_finance_reconciliation`
- `20261129151238` — `pos_refund_void_compensation_atomic`
- `20261129151338` — `pos_refund_ledger_immutability_and_limits`
- `20261129151410` — `pos_payment_success_dispatch_kds`
- `20261129151614` — `pos_refund_requires_verified_tender`
- `20261129152426` — `pos_midtrans_snap_transaction_persistence`
- `20261129152910` — `pos_refund_approval_version_and_claim_context`
- `20261129153253` — `pos_reseller_hq_payment_instructions`
- `20261129153402` — `pos_reseller_payment_instruction_vault_publish`
- `20261129163650` — `pos_manual_approval_atomic_tender_finalize`
- `20261129165134` — `pos_unified_manual_midtrans_settlement_reconciliation`
- `20261129165214` — `pos_settlement_actor_authorization_null_guard`
- `20261129171431` — `pos_cash_tender_receipt_finance_finalization`
- `20261129171529` — `kds_ticket_item_tenant_scope`
- `20261129172109` — `admin_profile_audited_security_definer_owner_guard`
- `20261129172425` — `20261130102000_pos_cash_tender_receipt_finance_finalization`
- `20261129172429` — `20261130102500_kds_ticket_item_tenant_scope`
- `20261129172431` — `20261130103000_admin_profile_audited_security_definer_owner_guard`
- `20261129172434` — `20261130110000_tenant_invite_auth_lookup_security_definer`
- `20261129191152` — `pos_midtrans_snap_v4_redirect_allowlist`

## Verified schema-level finding: cash tender allocation

Source file `20261129133000_pos_single_cash_tender_allocation.sql` is not present in applied history by version or migration name/suffix. Read-only inspection of staging also found:
- `public.pos_sale_tenders` exists with unique constraint `(sale_id, tender_sequence)`;
- `public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)` exists;
- its live function definition does not contain an INSERT into `public.pos_sale_tenders`;
- no trigger on `public.pos_sales` independently inserts tender rows.

Therefore the tender table's existence does not prove that cash tender allocation is wired to the POS sale path. This is a confirmed functional source/schema gap. Fix only through a narrowly scoped forward migration after review of the complete live function and dependent RPC behavior. Do not apply the older source migration wholesale: it replaces the complete sale RPC and could overwrite later changes.

## Reconciliation procedure still required

1. Recover source SQL or immutable commit provenance for the 30 applied-only records.
2. Compare recovered SQL with the current catalog: tables, columns, constraints, indexes, triggers, policies, grants, functions, and function ACL/security mode.
3. Compare the 8 name/suffix-equivalent version-drift pairs against their exact source bytes and applied effects; do not change migration history based on filename alone.
4. Inspect the 1 unmatched source file(s) to determine whether effects were superseded, manually applied, or genuinely omitted.
5. Produce an object-level disposition for every applied-only migration before any further targeted migration.
6. Keep staging migration replay, authenticated E2E, and explicit approval as release gates.

## Disposition

- No bulk apply.
- No migration replacement or history rewrite.
- No changes to production.
- No merge or release approval implied by this report.
- Migration provenance status remains **PARTIAL / BLOCKED pending SQL provenance and object-level schema diff**.
