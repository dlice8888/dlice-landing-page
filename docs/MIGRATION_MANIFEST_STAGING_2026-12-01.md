# Staging migration manifest — 2026-12-01

**Project:** `higoadrzxnhzbbwhdbmh` (D’Lice staging)  
**Source repository:** `dlice8888/dlice-landing-page`  
**Audited source ref:** `feat/executive-pos-order-workflows-20261128`  
**Audited source head before manifest commit:** `052d5281b2166b1bb925dedb89bc8d661113c5cb`  
**Staging migration ledger:** 111 applied entries  
**Latest applied version:** `20261129191152` (`pos_midtrans_snap_v4_redirect_allowlist`)

## Interpretation

This is a version/name/source-path manifest, not permission to run migrations. The 111 staging ledger entries were read from Supabase migration history. Each corresponding source path was fetched successfully from the audited PR #164 branch in the same review.

The Supabase migration ledger exposes version and name, but does not store the original SQL content hash. Therefore **source-path presence does not prove that the exact SQL bytes currently in Git are identical to the bytes originally applied to staging**. Selected live catalog probes are recorded in the PR #164 RPC crosswalk; complete per-version semantic schema equivalence and backup/preflight remain separate gates.

No staging migration, SQL mutation, backup operation, Edge Function deployment, production change, merge, or release-flag change was performed to create this manifest.

## Manifest

| Version | Migration name | Source path | Staging ledger | Candidate source |
|---|---|---|---|---|
| 20261017183506 | `initial_dlice_ordering_schema` | `supabase/migrations/20261017183506_initial_dlice_ordering_schema.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017183509 | `index_ordering_foreign_keys` | `supabase/migrations/20261017183509_index_ordering_foreign_keys.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017183535 | `atomic_checkout_and_private_payment_proofs` | `supabase/migrations/20261017183535_atomic_checkout_and_private_payment_proofs.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017183537 | `seed_dlice_catalog` | `supabase/migrations/20261017183537_seed_dlice_catalog.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017183540 | `admin_role_permissions` | `supabase/migrations/20261017183540_admin_role_permissions.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017183542 | `product_catalog_storage` | `supabase/migrations/20261017183542_product_catalog_storage.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017184921 | `admin_username_accounts` | `supabase/migrations/20261017184921_admin_username_accounts.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017205317 | `receipt_payment_notification_gates` | `supabase/migrations/20261017205317_receipt_payment_notification_gates.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261017205718 | `payment_assets_and_settings_seed` | `supabase/migrations/20261017205718_payment_assets_and_settings_seed.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261019183939 | `add_free_rate_limiting` | `supabase/migrations/20261019183939_add_free_rate_limiting.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261019184047 | `add_privacy_preserving_funnel_metrics` | `supabase/migrations/20261019184047_add_privacy_preserving_funnel_metrics.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261019185240 | `atomic_payment_verification` | `supabase/migrations/20261019185240_atomic_payment_verification.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261019185629 | `atomic_operational_status_changes` | `supabase/migrations/20261019185629_atomic_operational_status_changes.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020160307 | `lock_internal_table_rls` | `supabase/migrations/20261020160307_lock_internal_table_rls.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020171825 | `safe_operational_retention_and_rpc_acl` | `supabase/migrations/20261020171825_safe_operational_retention_and_rpc_acl.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020185740 | `align_product_copy_and_prices` | `supabase/migrations/20261020185740_align_product_copy_and_prices.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020193327 | `multi_branch_pos_erp_foundation` | `supabase/migrations/20261020193327_multi_branch_pos_erp_foundation.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020193920 | `index_erp_foreign_keys` | `supabase/migrations/20261020193920_index_erp_foreign_keys.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020194817 | `order_fulfillment_production_finance_controls` | `supabase/migrations/20261020194817_order_fulfillment_production_finance_controls.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020195004 | `atomic_purchase_receiving_and_production_consumption` | `supabase/migrations/20261020195004_atomic_purchase_receiving_and_production_consumption.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020201601 | `branch_routed_online_checkout_capacity` | `supabase/migrations/20261020201601_branch_routed_online_checkout_capacity.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020201654 | `finance_refund_settlement_and_period_guards` | `supabase/migrations/20261020201654_finance_refund_settlement_and_period_guards.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020201715 | `branch_capacity_on_order_edits` | `supabase/migrations/20261020201715_branch_capacity_on_order_edits.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020201812 | `atomic_payment_settlement_matching` | `supabase/migrations/20261020201812_atomic_payment_settlement_matching.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020202158 | `immutable_final_refund_records` | `supabase/migrations/20261020202158_immutable_final_refund_records.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020202449 | `settlement_match_only_paid_payments` | `supabase/migrations/20261020202449_settlement_match_only_paid_payments.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020202805 | `refund_guard_all_updates` | `supabase/migrations/20261020202805_refund_guard_all_updates.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020202830 | `atomic_recipe_version_activation` | `supabase/migrations/20261020202830_atomic_recipe_version_activation.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261020202841 | `deterministic_production_stock_lock_order` | `supabase/migrations/20261020202841_deterministic_production_stock_lock_order.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261021150339 | `deny_direct_client_access_on_internal_tables` | `supabase/migrations/20261021150339_deny_direct_client_access_on_internal_tables.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261021151246 | `branch_timezone_checkout_cutoff` | `supabase/migrations/20261021151246_branch_timezone_checkout_cutoff.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261021151524 | `index_remaining_erp_foreign_keys` | `supabase/migrations/20261021151524_index_remaining_erp_foreign_keys.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261021182634 | `branch_operation_checklists` | `supabase/migrations/20261021182634_branch_operation_checklists.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261022124132 | `stock_transfers_and_counts` | `supabase/migrations/20261022124132_stock_transfers_and_counts.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261022130135 | `stock_transfer_approval_pick_reconcile` | `supabase/migrations/20261022130135_stock_transfer_approval_pick_reconcile.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261022140302 | `add_missing_fk_supporting_indexes` | `supabase/migrations/20261022140302_add_missing_fk_supporting_indexes.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023003006 | `revoke_direct_client_access_stock_workflows` | `supabase/migrations/20261023003006_revoke_direct_client_access_stock_workflows.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023160257 | `purchase_requisitions` | `supabase/migrations/20261023160257_purchase_requisitions.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023160440 | `purchase_requisition_conversion_index` | `supabase/migrations/20261023160440_purchase_requisition_conversion_index.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023175347 | `kitchen_kds_idempotency_modifiers` | `supabase/migrations/20261023175347_kitchen_kds_idempotency_modifiers.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023175514 | `tenant_branch_platform_foundation` | `supabase/migrations/20261023175514_tenant_branch_platform_foundation.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023175946 | `tenant_branch_integrity_constraints` | `supabase/migrations/20261023175946_tenant_branch_integrity_constraints.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261023180455 | `kds_pos_deferred_dispatch` | `supabase/migrations/20261023180455_kds_pos_deferred_dispatch.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261025115812 | `fix_pos_idempotency_digest_schema` | `supabase/migrations/20261025115812_fix_pos_idempotency_digest_schema.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261027112330 | `explicit_deny_policies_server_only_tables` | `supabase/migrations/20261027112330_explicit_deny_policies_server_only_tables.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261027140145 | `revoke_client_execute_on_trigger_only_functions` | `supabase/migrations/20261027140145_revoke_client_execute_on_trigger_only_functions.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261118165519 | `20261118193000_revoke_public_stock_workflow_rpc_execute` | `supabase/migrations/20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261119155309 | `add_branch_worker_profile_role` | `supabase/migrations/20261119155309_add_branch_worker_profile_role.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261119182606 | `revoke_default_public_function_execute` | `supabase/migrations/20261119182606_revoke_default_public_function_execute.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121018 | `atomic_owner_and_tenant_bootstrap` | `supabase/migrations/20261124121018_atomic_owner_and_tenant_bootstrap.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121026 | `command_center_summary` | `supabase/migrations/20261124121026_command_center_summary.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121032 | `atomic_branch_checklist_audit` | `supabase/migrations/20261124121032_atomic_branch_checklist_audit.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121039 | `harden_owner_metadata_boolean` | `supabase/migrations/20261124121039_harden_owner_metadata_boolean.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121046 | `enforce_same_tenant_stock_transfers` | `supabase/migrations/20261124121046_enforce_same_tenant_stock_transfers.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121053 | `atomic_admin_permission_audit` | `supabase/migrations/20261124121053_atomic_admin_permission_audit.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121059 | `add_fk_covering_indexes` | `supabase/migrations/20261124121059_add_fk_covering_indexes.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121105 | `atomic_tenant_invite_lifecycle` | `supabase/migrations/20261124121105_atomic_tenant_invite_lifecycle.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121111 | `remove_redundant_zero_scan_indexes` | `supabase/migrations/20261124121111_remove_redundant_zero_scan_indexes.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121118 | `atomic_admin_profile_mutation_audit` | `supabase/migrations/20261124121118_atomic_admin_profile_mutation_audit.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121124 | `atomic_branch_assignment_audit` | `supabase/migrations/20261124121124_atomic_branch_assignment_audit.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124121515 | `index_branch_operation_checklist_updated_by` | `supabase/migrations/20261124121515_index_branch_operation_checklist_updated_by.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124134101 | `20261124193500_pos_checkout_lifecycle` | `supabase/migrations/20261124134101_20261124193500_pos_checkout_lifecycle.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261124134222 | `pos_checkout_fk_supporting_indexes` | `supabase/migrations/20261124134222_pos_checkout_fk_supporting_indexes.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128025950 | `20261126192455_crm_loyalty_financial_close` | `supabase/migrations/20261128025950_20261126192455_crm_loyalty_financial_close.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030011 | `20261126192458_hr_workforce_payroll_finance` | `supabase/migrations/20261128030011_20261126192458_hr_workforce_payroll_finance.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030020 | `20261126192501_delivery_fulfillment_provider` | `supabase/migrations/20261128030020_20261126192501_delivery_fulfillment_provider.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030021 | `20261126192504_franchise_expansion` | `supabase/migrations/20261128030021_20261126192504_franchise_expansion.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030024 | `20261126192506_procurement_supplier` | `supabase/migrations/20261128030024_20261126192506_procurement_supplier.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030026 | `20261126192509_bi_analytics` | `supabase/migrations/20261128030026_20261126192509_bi_analytics.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030028 | `20261126192512_saas_tenant_billing` | `supabase/migrations/20261128030028_20261126192512_saas_tenant_billing.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030031 | `20261126192514_executive_command_center` | `supabase/migrations/20261128030031_20261126192514_executive_command_center.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128030033 | `20261128024514_branch_operations_persistence` | `supabase/migrations/20261128030033_20261128024514_branch_operations_persistence.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261128083515 | `revoke_service_role_receipt_trigger_execute` | `supabase/migrations/20261128083515_revoke_service_role_receipt_trigger_execute.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104739 | `20261128102000_executive_approval_center` | `supabase/migrations/20261129104739_20261128102000_executive_approval_center.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104905 | `20261128101500_executive_sales_monitor` | `supabase/migrations/20261129104905_20261128101500_executive_sales_monitor.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104908 | `20261128103000_pos_shift_cash_workflow` | `supabase/migrations/20261129104908_20261128103000_pos_shift_cash_workflow.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104911 | `20261128103500_order_state_transition_atomic` | `supabase/migrations/20261129104911_20261128103500_order_state_transition_atomic.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104914 | `20261128104000_pos_sale_fulfillment_types` | `supabase/migrations/20261129104914_20261128104000_pos_sale_fulfillment_types.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104916 | `20261129050000_menu_recipe_workflows` | `supabase/migrations/20261129104916_20261129050000_menu_recipe_workflows.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104919 | `20261129051000_kitchen_production_workflows` | `supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104922 | `20261129100000_order_management_workflows` | `supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129104925 | `20261129153000_refund_request_atomic` | `supabase/migrations/20261129104925_20261129153000_refund_request_atomic.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129144343 | `tenant_account_type_hq_authority` | `supabase/migrations/20261129144343_tenant_account_type_hq_authority.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129144700 | `tenant_account_type_actor_fk_index` | `supabase/migrations/20261129144700_tenant_account_type_actor_fk_index.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129145201 | `pos_payment_intent_midtrans_event_atomic` | `supabase/migrations/20261129145201_pos_payment_intent_midtrans_event_atomic.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129145243 | `pos_midtrans_event_guard_and_receipt_snapshot_fix` | `supabase/migrations/20261129145243_pos_midtrans_event_guard_and_receipt_snapshot_fix.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129145439 | `pos_reseller_manual_approval_and_tender_atomic` | `supabase/migrations/20261129145439_pos_reseller_manual_approval_and_tender_atomic.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129145823 | `pos_midtrans_duplicate_success_guard` | `supabase/migrations/20261129145823_pos_midtrans_duplicate_success_guard.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129150019 | `pos_payment_ledger_fk_indexes` | `supabase/migrations/20261129150019_pos_payment_ledger_fk_indexes.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129150426 | `pos_manual_proof_object_validation` | `supabase/migrations/20261129150426_pos_manual_proof_object_validation.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129150921 | `pos_midtrans_settlement_finance_reconciliation` | `supabase/migrations/20261129150921_pos_midtrans_settlement_finance_reconciliation.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129151238 | `pos_refund_void_compensation_atomic` | `supabase/migrations/20261129151238_pos_refund_void_compensation_atomic.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129151338 | `pos_refund_ledger_immutability_and_limits` | `supabase/migrations/20261129151338_pos_refund_ledger_immutability_and_limits.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129151410 | `pos_payment_success_dispatch_kds` | `supabase/migrations/20261129151410_pos_payment_success_dispatch_kds.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129151614 | `pos_refund_requires_verified_tender` | `supabase/migrations/20261129151614_pos_refund_requires_verified_tender.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129152426 | `pos_midtrans_snap_transaction_persistence` | `supabase/migrations/20261129152426_pos_midtrans_snap_transaction_persistence.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129152910 | `pos_refund_approval_version_and_claim_context` | `supabase/migrations/20261129152910_pos_refund_approval_version_and_claim_context.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129153253 | `pos_reseller_hq_payment_instructions` | `supabase/migrations/20261129153253_pos_reseller_hq_payment_instructions.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129153402 | `pos_reseller_payment_instruction_vault_publish` | `supabase/migrations/20261129153402_pos_reseller_payment_instruction_vault_publish.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129163650 | `pos_manual_approval_atomic_tender_finalize` | `supabase/migrations/20261129163650_pos_manual_approval_atomic_tender_finalize.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129165134 | `pos_unified_manual_midtrans_settlement_reconciliation` | `supabase/migrations/20261129165134_pos_unified_manual_midtrans_settlement_reconciliation.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129165214 | `pos_settlement_actor_authorization_null_guard` | `supabase/migrations/20261129165214_pos_settlement_actor_authorization_null_guard.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129171431 | `pos_cash_tender_receipt_finance_finalization` | `supabase/migrations/20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129171529 | `kds_ticket_item_tenant_scope` | `supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129172109 | `admin_profile_audited_security_definer_owner_guard` | `supabase/migrations/20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129172425 | `20261130102000_pos_cash_tender_receipt_finance_finalization` | `supabase/migrations/20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129172429 | `20261130102500_kds_ticket_item_tenant_scope` | `supabase/migrations/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129172431 | `20261130103000_admin_profile_audited_security_definer_owner_guard` | `supabase/migrations/20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129172434 | `20261130110000_tenant_invite_auth_lookup_security_definer` | `supabase/migrations/20261129172434_20261130110000_tenant_invite_auth_lookup_security_definer.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129190914 | `crm_customer_segmentation_atomic` | `supabase/migrations/20261129190914_crm_customer_segmentation_atomic.sql` | APPLIED | SOURCE PATH VERIFIED |
| 20261129191152 | `pos_midtrans_snap_v4_redirect_allowlist` | `supabase/migrations/20261129191152_pos_midtrans_snap_v4_redirect_allowlist.sql` | APPLIED | SOURCE PATH VERIFIED |

## Promotion gates

1. Review each source file and compare its effects with live staging schema/catalog state; do not infer byte-for-byte equality from migration history.
2. Record source blob SHA and semantic object evidence for every migration before any new staging migration.
3. Verify an independently restorable backup and capture preflight schema/data/row-count evidence.
4. Replay the complete candidate chain on a disposable database and retain logs/pgTAP output for the exact source head.
5. Obtain explicit Owner approval for a staging migration window. Production remains audit-only.
