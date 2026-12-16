# Applied migration ↔ source crosswalk — 14 December 2026

Repository: `dlice8888/dlice-landing-page`  
Staging Supabase project: `higoadrzxnhzbbwhdbmh`  
Staging HEAD: `68f9a876b7d7162ebfd31edd0e1d3f83ed195e8b`

## Reconciliation result

- Live applied history: **145** versions.
- SQL source files on Staging branch: **138**.
- Additional source files found in open candidate PR branches: **7**.
- Unique candidate source versions across Staging + PR #279 + PR #289 + PR #291: **145**.
- Applied versions without a candidate source: **0**.
- Candidate source versions absent from applied history: **0**.
- Version/name mismatches after normalizing the two supported naming forms (full filename stem or suffix after the 14-digit applied version): **0**.
- Duplicate versions across candidate branches with differing Git blob SHA: **0**.

This certifies version/name coverage across the inspected branches. A Git blob SHA is repository content identity, **not** a checksum stored in `supabase_migrations.schema_migrations`; Supabase migration history does not retain the SQL body checksum. Therefore this report does not claim byte-for-byte applied-body verification for all 145 versions. The earlier `APPLIED_MIGRATION_SOURCE_PROVENANCE_20261212.md` contains body MD5 evidence for the six restored Procurement/Finance sources.

## Seven source files not yet present on Staging

- `20261212063325` — `supabase/migrations/20261212063325_20261211220000_procurement_supplier_invoice_intake.sql` — PR #279 / forward procurement
- `20261212063328` — `supabase/migrations/20261212063328_20261211220100_procurement_supplier_three_way_ap.sql` — PR #279 / forward procurement
- `20261212063330` — `supabase/migrations/20261212063330_20261211220200_procurement_supplier_payment_settlement.sql` — PR #279 / forward procurement
- `20261212063335` — `supabase/migrations/20261212063335_20261212100000_procurement_ap_tenant_scoped_coa.sql` — PR #279 / forward procurement
- `20261212070155` — `supabase/migrations/20261212070155_procurement_ap_owner_mapping_approver.sql` — PR #279 / forward procurement
- `20261212164649` — `supabase/migrations/20261212164649_20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc.sql` — PR #289 / canonical owner
- `20261212192430` — `supabase/migrations/20261212192430_canonical_tenant_display_names.sql` — PR #291 / tenant naming

These are source-recovery/provenance items, not migrations to reapply. The five Procurement files are present in both PR #279 and PR #289 with matching Git blob SHA. The ACL resolver source is present in PR #289. The canonical tenant display source is present in PR #291. Preserve their owning PRs and dependencies until the source files are integrated into the receiving domain branch and replayed on a clean disposable database.

## Complete 145-version crosswalk

| Applied version | History name | Source filename | Git blob SHA | Source location |
|---|---|---|---|---|
| `20261017183506` | `initial_dlice_ordering_schema` | `20261017183506_initial_dlice_ordering_schema.sql` | `4e3845519222a225503a8671d6b10f63327feb83` | staging |
| `20261017183509` | `index_ordering_foreign_keys` | `20261017183509_index_ordering_foreign_keys.sql` | `7069c9f2034c3838977afd8d442392667f711a90` | staging |
| `20261017183535` | `atomic_checkout_and_private_payment_proofs` | `20261017183535_atomic_checkout_and_private_payment_proofs.sql` | `d6c88a9ce8fb7bc3ff4a3b081654a0ccf09d7bbf` | staging |
| `20261017183537` | `seed_dlice_catalog` | `20261017183537_seed_dlice_catalog.sql` | `be2610386c29ec49f0f244cdd7cc43be942d12dd` | staging |
| `20261017183540` | `admin_role_permissions` | `20261017183540_admin_role_permissions.sql` | `271797e37de639e8d9a116979a99e1adaf7ae881` | staging |
| `20261017183542` | `product_catalog_storage` | `20261017183542_product_catalog_storage.sql` | `cb17e408a5e50a18faf3fdb78492551a909d62ab` | staging |
| `20261017184921` | `admin_username_accounts` | `20261017184921_admin_username_accounts.sql` | `8e635e90a8aeef6991d0dbc56fdbdc9d25936a60` | staging |
| `20261017205317` | `receipt_payment_notification_gates` | `20261017205317_receipt_payment_notification_gates.sql` | `46a4224559d6b86d2c77549aea79ddafd56ba046` | staging |
| `20261017205718` | `payment_assets_and_settings_seed` | `20261017205718_payment_assets_and_settings_seed.sql` | `b3f662993cc098ee6499d5485b9ce7511dfc7648` | staging |
| `20261019183939` | `add_free_rate_limiting` | `20261019183939_add_free_rate_limiting.sql` | `d790435727b89da257eeddd5ea00c6b507cd2a4d` | staging |
| `20261019184047` | `add_privacy_preserving_funnel_metrics` | `20261019184047_add_privacy_preserving_funnel_metrics.sql` | `6191d03f50b4834834c94a9e1f8bd5327e80d662` | staging |
| `20261019185240` | `atomic_payment_verification` | `20261019185240_atomic_payment_verification.sql` | `28e4d8e0cbfd650deb55a62da3815b04f36bb821` | staging |
| `20261019185629` | `atomic_operational_status_changes` | `20261019185629_atomic_operational_status_changes.sql` | `af8259a093d1d312742df8169f97cad8ae43aa9e` | staging |
| `20261020160307` | `lock_internal_table_rls` | `20261020160307_lock_internal_table_rls.sql` | `a4abf5f1226be379f19ffb402db6c82a3e57f6d3` | staging |
| `20261020171825` | `safe_operational_retention_and_rpc_acl` | `20261020171825_safe_operational_retention_and_rpc_acl.sql` | `0a0a2fe8a72f696fc42f9b2ed25b054dd2b4cd56` | staging |
| `20261020185740` | `align_product_copy_and_prices` | `20261020185740_align_product_copy_and_prices.sql` | `de0e6d18c2f8605a3e7302eeb23b4a5dac915d81` | staging |
| `20261020193327` | `multi_branch_pos_erp_foundation` | `20261020193327_multi_branch_pos_erp_foundation.sql` | `b5c6bb6b65aa49aad2ac28b42a3839ec01e88436` | staging |
| `20261020193920` | `index_erp_foreign_keys` | `20261020193920_index_erp_foreign_keys.sql` | `0dde14b4d5c457093edb78f1d05558b4d0c8c1aa` | staging |
| `20261020194817` | `order_fulfillment_production_finance_controls` | `20261020194817_order_fulfillment_production_finance_controls.sql` | `ce0e70333e4de5cecd8eed68533969f81f1e91e3` | staging |
| `20261020195004` | `atomic_purchase_receiving_and_production_consumption` | `20261020195004_atomic_purchase_receiving_and_production_consumption.sql` | `fa1ae70ed73611c1dedf8d4c13d1d925df6aa166` | staging |
| `20261020201601` | `branch_routed_online_checkout_capacity` | `20261020201601_branch_routed_online_checkout_capacity.sql` | `3ec84618244306ed5097409769872288c096867b` | staging |
| `20261020201654` | `finance_refund_settlement_and_period_guards` | `20261020201654_finance_refund_settlement_and_period_guards.sql` | `688249d534bbd795739c744f9add490d0775690c` | staging |
| `20261020201715` | `branch_capacity_on_order_edits` | `20261020201715_branch_capacity_on_order_edits.sql` | `0f865eb7a98ab17181f4c64028065a8203adbc70` | staging |
| `20261020201812` | `atomic_payment_settlement_matching` | `20261020201812_atomic_payment_settlement_matching.sql` | `0c3346e1c736e9e7c747463975037db9fe50d070` | staging |
| `20261020202158` | `immutable_final_refund_records` | `20261020202158_immutable_final_refund_records.sql` | `1f2b98779e24f744fba05bc7de4d8d719a4b7477` | staging |
| `20261020202449` | `settlement_match_only_paid_payments` | `20261020202449_settlement_match_only_paid_payments.sql` | `ce7b3ef09a6bf2d101f11249048e3e9aed54c2ad` | staging |
| `20261020202805` | `refund_guard_all_updates` | `20261020202805_refund_guard_all_updates.sql` | `f306122c8b67f7fe0dbe623de970a541bf6ddc8d` | staging |
| `20261020202830` | `atomic_recipe_version_activation` | `20261020202830_atomic_recipe_version_activation.sql` | `a24065edc9e7f15d7e70ad48c75e4b2fc1deed5a` | staging |
| `20261020202841` | `deterministic_production_stock_lock_order` | `20261020202841_deterministic_production_stock_lock_order.sql` | `2a1db436ca7b1415ce062873975f37398d9dbff8` | staging |
| `20261021150339` | `deny_direct_client_access_on_internal_tables` | `20261021150339_deny_direct_client_access_on_internal_tables.sql` | `0b66980e2fded9b04bc4ce99bb80de7f87e84996` | staging |
| `20261021151246` | `branch_timezone_checkout_cutoff` | `20261021151246_branch_timezone_checkout_cutoff.sql` | `7df15f5295304fb33a6b03ad2766b4f0e65e7835` | staging |
| `20261021151524` | `index_remaining_erp_foreign_keys` | `20261021151524_index_remaining_erp_foreign_keys.sql` | `6a71ecbe6dd5f5444d06934340495a678739758b` | staging |
| `20261021182634` | `branch_operation_checklists` | `20261021182634_branch_operation_checklists.sql` | `cefba7e4f32d581aaf9bbddc31e3d46ce9cfb6c1` | staging |
| `20261022124132` | `stock_transfers_and_counts` | `20261022124132_stock_transfers_and_counts.sql` | `3a7e31b55d109d2fc53f5346c09a61d7fc0d36f4` | staging |
| `20261022130135` | `stock_transfer_approval_pick_reconcile` | `20261022130135_stock_transfer_approval_pick_reconcile.sql` | `dbf1ceab58d41f7f2c6a110acd4a2037a6c307f8` | staging |
| `20261022140302` | `add_missing_fk_supporting_indexes` | `20261022140302_add_missing_fk_supporting_indexes.sql` | `bf3fa4bd0f0709156a44a60a9184a5b0742adefa` | staging |
| `20261023003006` | `revoke_direct_client_access_stock_workflows` | `20261023003006_revoke_direct_client_access_stock_workflows.sql` | `1a2f93f560b35d1cf66632748ff1d6ed1f5d7852` | staging |
| `20261023160257` | `purchase_requisitions` | `20261023160257_purchase_requisitions.sql` | `1841aa7c879444f1fe980a18cc9c9dae5f946aa3` | staging |
| `20261023160440` | `purchase_requisition_conversion_index` | `20261023160440_purchase_requisition_conversion_index.sql` | `1c3063d0d4221c99e620ff425e8e150a47ad875e` | staging |
| `20261023175347` | `kitchen_kds_idempotency_modifiers` | `20261023175347_kitchen_kds_idempotency_modifiers.sql` | `2c7bca9a98c99463e838d8011912e256c64afdb7` | staging |
| `20261023175514` | `tenant_branch_platform_foundation` | `20261023175514_tenant_branch_platform_foundation.sql` | `4df7c93aa13538b80bacf4f5ae86cbde71369960` | staging |
| `20261023175946` | `tenant_branch_integrity_constraints` | `20261023175946_tenant_branch_integrity_constraints.sql` | `9fda93c40b3326c5a7b26df94a8f9ad7fe267a4e` | staging |
| `20261023180455` | `kds_pos_deferred_dispatch` | `20261023180455_kds_pos_deferred_dispatch.sql` | `9038001cdbcb354d4db9b0e1e64405d63e2487ff` | staging |
| `20261025115812` | `fix_pos_idempotency_digest_schema` | `20261025115812_fix_pos_idempotency_digest_schema.sql` | `0057f56ed38d8f3949faf5bcfb005d2062d6835e` | staging |
| `20261027112330` | `explicit_deny_policies_server_only_tables` | `20261027112330_explicit_deny_policies_server_only_tables.sql` | `1d94405da9e4d68f1e758c46435f97c9e7ce8d9f` | staging |
| `20261027140145` | `revoke_client_execute_on_trigger_only_functions` | `20261027140145_revoke_client_execute_on_trigger_only_functions.sql` | `05de44f74943065ee52bcb19780f8b3c071bc9e8` | staging |
| `20261118165519` | `20261118193000_revoke_public_stock_workflow_rpc_execute` | `20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql` | `1ccd71f1df67eccae42e43e260fe601e9e8c36a5` | staging |
| `20261119155309` | `add_branch_worker_profile_role` | `20261119155309_add_branch_worker_profile_role.sql` | `0fe9ebcf658b5161e79fa786ad698cd20669d111` | staging |
| `20261119182606` | `revoke_default_public_function_execute` | `20261119182606_revoke_default_public_function_execute.sql` | `c5dfaa8d7fc84e9b827e29b020715345ceb04994` | staging |
| `20261124121018` | `atomic_owner_and_tenant_bootstrap` | `20261124121018_atomic_owner_and_tenant_bootstrap.sql` | `a1a47ed164d5478f949aaf4bc5c5dfcd3b355f73` | staging |
| `20261124121026` | `command_center_summary` | `20261124121026_command_center_summary.sql` | `920955e894434941d9d80b01870dfcdba8c42bc3` | staging |
| `20261124121032` | `atomic_branch_checklist_audit` | `20261124121032_atomic_branch_checklist_audit.sql` | `c81e640e260803ce1961d2ecbbf59f8f0c3623a0` | staging |
| `20261124121039` | `harden_owner_metadata_boolean` | `20261124121039_harden_owner_metadata_boolean.sql` | `5b9d0374288ee309c0b24b486e719508af4fd14c` | staging |
| `20261124121046` | `enforce_same_tenant_stock_transfers` | `20261124121046_enforce_same_tenant_stock_transfers.sql` | `17141395c6dde1a4ae56d6b5784740ebea115451` | staging |
| `20261124121053` | `atomic_admin_permission_audit` | `20261124121053_atomic_admin_permission_audit.sql` | `e76e52d4270e0a828212ad1e4e67f28f4463c5d2` | staging |
| `20261124121059` | `add_fk_covering_indexes` | `20261124121059_add_fk_covering_indexes.sql` | `218db345468c9e26fa67966b5261cc4803f28cd4` | staging |
| `20261124121105` | `atomic_tenant_invite_lifecycle` | `20261124121105_atomic_tenant_invite_lifecycle.sql` | `faa9bca2661ac8cb4c5e83710c3b3a5fd7864cbc` | staging |
| `20261124121111` | `remove_redundant_zero_scan_indexes` | `20261124121111_remove_redundant_zero_scan_indexes.sql` | `51dd306c3da674326bf12ef1b0edec5f13ab7963` | staging |
| `20261124121118` | `atomic_admin_profile_mutation_audit` | `20261124121118_atomic_admin_profile_mutation_audit.sql` | `8bacc8423278dba80bcb287913e228df1669898a` | staging |
| `20261124121124` | `atomic_branch_assignment_audit` | `20261124121124_atomic_branch_assignment_audit.sql` | `6e59dae7adeb961ba5a2925a30df8a4890602d81` | staging |
| `20261124121515` | `index_branch_operation_checklist_updated_by` | `20261124121515_index_branch_operation_checklist_updated_by.sql` | `0cf042f9134f357837b4ffade4536f420d123ea9` | staging |
| `20261124134101` | `20261124193500_pos_checkout_lifecycle` | `20261124134101_20261124193500_pos_checkout_lifecycle.sql` | `572c3ed6ba4db7c94d8a5f78de8d76de4d5bd95c` | staging |
| `20261124134222` | `pos_checkout_fk_supporting_indexes` | `20261124134222_pos_checkout_fk_supporting_indexes.sql` | `117aa384c2d8af2b15cdbc381d9dc87a977d74ef` | staging |
| `20261128025950` | `20261126192455_crm_loyalty_financial_close` | `20261128025950_20261126192455_crm_loyalty_financial_close.sql` | `9c09d6b697224592cffb50a8c4d6235f3722052a` | staging |
| `20261128030011` | `20261126192458_hr_workforce_payroll_finance` | `20261128030011_20261126192458_hr_workforce_payroll_finance.sql` | `4b1acff0915f25eafcb26b9fbcd088def34a3465` | staging |
| `20261128030020` | `20261126192501_delivery_fulfillment_provider` | `20261128030020_20261126192501_delivery_fulfillment_provider.sql` | `4da7ae1346267096316c225d3de5e50ef076cad6` | staging |
| `20261128030021` | `20261126192504_franchise_expansion` | `20261128030021_20261126192504_franchise_expansion.sql` | `604495ccee6632c909406b0982bf1c41b2bd6a88` | staging |
| `20261128030024` | `20261126192506_procurement_supplier` | `20261128030024_20261126192506_procurement_supplier.sql` | `8d245dcce4adb394e69f787f268a4be246d778cb` | staging |
| `20261128030026` | `20261126192509_bi_analytics` | `20261128030026_20261126192509_bi_analytics.sql` | `739529bc16cc6e4a3f005e818be66524f67ce20f` | staging |
| `20261128030028` | `20261126192512_saas_tenant_billing` | `20261128030028_20261126192512_saas_tenant_billing.sql` | `4f10fa96bb8d39c360588238ee805f8930038a8e` | staging |
| `20261128030031` | `20261126192514_executive_command_center` | `20261128030031_20261126192514_executive_command_center.sql` | `aec50090e33d26d67e2c76001617cf0ae18a8164` | staging |
| `20261128030033` | `20261128024514_branch_operations_persistence` | `20261128030033_20261128024514_branch_operations_persistence.sql` | `b86872403aa70a65e46d7a2c5e785ef6e0ee77cc` | staging |
| `20261128083515` | `revoke_service_role_receipt_trigger_execute` | `20261128083515_revoke_service_role_receipt_trigger_execute.sql` | `2da48ce2d793457b39e04e898c9a9555b3a7875f` | staging |
| `20261129104739` | `20261128102000_executive_approval_center` | `20261129104739_20261128102000_executive_approval_center.sql` | `2718f27ac73cb9adcb9afc222f8a7c03425a7674` | staging |
| `20261129104905` | `20261128101500_executive_sales_monitor` | `20261129104905_20261128101500_executive_sales_monitor.sql` | `58ef1c259ce1dc4f5864b9402c05b6d6b284a707` | staging |
| `20261129104908` | `20261128103000_pos_shift_cash_workflow` | `20261129104908_20261128103000_pos_shift_cash_workflow.sql` | `18f2ab2bef55ca01aa4833b28b6e65e4af9d397f` | staging |
| `20261129104911` | `20261128103500_order_state_transition_atomic` | `20261129104911_20261128103500_order_state_transition_atomic.sql` | `522d5b0e68c0e8e556ef5ec64832f6877ca4f37d` | staging |
| `20261129104914` | `20261128104000_pos_sale_fulfillment_types` | `20261129104914_20261128104000_pos_sale_fulfillment_types.sql` | `499ac1ec9480dad0f89967ceacfe3b1e0e31a2c1` | staging |
| `20261129104916` | `20261129050000_menu_recipe_workflows` | `20261129104916_20261129050000_menu_recipe_workflows.sql` | `abffa343058a48c07e722dbb12f172540aed28a4` | staging |
| `20261129104919` | `20261129051000_kitchen_production_workflows` | `20261129104919_20261129051000_kitchen_production_workflows.sql` | `c60994be66b77b9e8c32f38869ac61e701d2ca45` | staging |
| `20261129104922` | `20261129100000_order_management_workflows` | `20261129104922_20261129100000_order_management_workflows.sql` | `5de2bdcb9606ab587f774057220f9419c8f43af6` | staging |
| `20261129104925` | `20261129153000_refund_request_atomic` | `20261129104925_20261129153000_refund_request_atomic.sql` | `3bc9c0edae7dc056f0f6f85d288d0467c20e233b` | staging |
| `20261129133000` | `pos_single_cash_tender_allocation` | `20261129133000_pos_single_cash_tender_allocation.sql` | `6a25092327c2d5889ddaa228b3b99c46728a9612` | staging |
| `20261129144343` | `tenant_account_type_hq_authority` | `20261129144343_tenant_account_type_hq_authority.sql` | `4763c9af53011a76583cf857af86a9af6ea0272e` | staging |
| `20261129144700` | `tenant_account_type_actor_fk_index` | `20261129144700_tenant_account_type_actor_fk_index.sql` | `e8643c4bb618c8384a3beb36d20f5b4fe137881f` | staging |
| `20261129145201` | `pos_payment_intent_midtrans_event_atomic` | `20261129145201_pos_payment_intent_midtrans_event_atomic.sql` | `a00c8a4de33cfae2e44c285a0210ebe649e04e8f` | staging |
| `20261129145243` | `pos_midtrans_event_guard_and_receipt_snapshot_fix` | `20261129145243_pos_midtrans_event_guard_and_receipt_snapshot_fix.sql` | `1123978aa263b991c870572aaa7bf096cdfee6e8` | staging |
| `20261129145439` | `pos_reseller_manual_approval_and_tender_atomic` | `20261129145439_pos_reseller_manual_approval_and_tender_atomic.sql` | `77bd5bd5dc3f0b66f87d12628af7b573dc94d1a8` | staging |
| `20261129145823` | `pos_midtrans_duplicate_success_guard` | `20261129145823_pos_midtrans_duplicate_success_guard.sql` | `855cce1c90b15a2a3fa6de108feffa72debbddc8` | staging |
| `20261129150019` | `pos_payment_ledger_fk_indexes` | `20261129150019_pos_payment_ledger_fk_indexes.sql` | `658910dbebeaa65cab2bcdb67568730f04681b2f` | staging |
| `20261129150426` | `pos_manual_proof_object_validation` | `20261129150426_pos_manual_proof_object_validation.sql` | `cd1784d377c2e3216d3c3f74fce3b2ef168267a9` | staging |
| `20261129150921` | `pos_midtrans_settlement_finance_reconciliation` | `20261129150921_pos_midtrans_settlement_finance_reconciliation.sql` | `0f89c8462046c8e53b6a63fb5ab904cb9b13e99f` | staging |
| `20261129151238` | `pos_refund_void_compensation_atomic` | `20261129151238_pos_refund_void_compensation_atomic.sql` | `a3a7377b10b2bacf91e96cc85f223b7fca9dc74d` | staging |
| `20261129151338` | `pos_refund_ledger_immutability_and_limits` | `20261129151338_pos_refund_ledger_immutability_and_limits.sql` | `ac1f03012c05773e9d25dec67fc377a9deb96f35` | staging |
| `20261129151410` | `pos_payment_success_dispatch_kds` | `20261129151410_pos_payment_success_dispatch_kds.sql` | `0daad932c98293d2b608d98b1502c107e5aa60c9` | staging |
| `20261129151614` | `pos_refund_requires_verified_tender` | `20261129151614_pos_refund_requires_verified_tender.sql` | `a46c47177f37c4b66c99b03957797a51f1973144` | staging |
| `20261129152426` | `pos_midtrans_snap_transaction_persistence` | `20261129152426_pos_midtrans_snap_transaction_persistence.sql` | `a2c821de8fda9145b24e804bd72125291bec217a` | staging |
| `20261129152910` | `pos_refund_approval_version_and_claim_context` | `20261129152910_pos_refund_approval_version_and_claim_context.sql` | `70014141d3d94ef7f0d4d35a5e81ca139b693a2e` | staging |
| `20261129153253` | `pos_reseller_hq_payment_instructions` | `20261129153253_pos_reseller_hq_payment_instructions.sql` | `6bc4baa22546e495a53043669e1555da2da8b464` | staging |
| `20261129153402` | `pos_reseller_payment_instruction_vault_publish` | `20261129153402_pos_reseller_payment_instruction_vault_publish.sql` | `373459933183f13d787c0a1cb9fdb6a860e8ac62` | staging |
| `20261129163650` | `pos_manual_approval_atomic_tender_finalize` | `20261129163650_pos_manual_approval_atomic_tender_finalize.sql` | `622999519057e4d563faf9faa44e4cb473e57b52` | staging |
| `20261129165134` | `pos_unified_manual_midtrans_settlement_reconciliation` | `20261129165134_pos_unified_manual_midtrans_settlement_reconciliation.sql` | `5945cb8b900ecaa9aa84abacf0159746ecf01908` | staging |
| `20261129165214` | `pos_settlement_actor_authorization_null_guard` | `20261129165214_pos_settlement_actor_authorization_null_guard.sql` | `fbc2a169798483c08bc3f142f064c6178b461e55` | staging |
| `20261129171431` | `pos_cash_tender_receipt_finance_finalization` | `20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` | staging |
| `20261129171529` | `kds_ticket_item_tenant_scope` | `20261129171529_kds_ticket_item_tenant_scope.sql` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` | staging |
| `20261129172109` | `admin_profile_audited_security_definer_owner_guard` | `20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` | staging |
| `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer` | `20261129172434_20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `0b7236e8ff2843f93e14ef97d10649d62b534539` | staging |
| `20261129190914` | `crm_customer_segmentation_atomic` | `20261129190914_crm_customer_segmentation_atomic.sql` | `516f6ea0dc61e0ff84134f1a6765678ae42153a9` | staging |
| `20261129191152` | `pos_midtrans_snap_v4_redirect_allowlist` | `20261129191152_pos_midtrans_snap_v4_redirect_allowlist.sql` | `d0d0423e64be5008a9b8b194e8846f5aeadda89b` | staging |
| `20261203130700` | `pos_cash_tender_allocation_forward_fix` | `20261203130700_pos_cash_tender_allocation_forward_fix.sql` | `401b47e56c4e957ca8b3efd27cbf6129b8775023` | staging |
| `20261203130729` | `tenant_cashier_membership_access_atomic` | `20261203130729_tenant_cashier_membership_access_atomic.sql` | `6cecf3658924f7435f327bd8690b67adef62cf3a` | staging |
| `20261203130840` | `pos_cash_reconciliation_idempotency_close_gate` | `20261203130840_pos_cash_reconciliation_idempotency_close_gate.sql` | `c508b508bd7d02ea515dd9542aab7ce00f7ab5c1` | staging |
| `20261203140622` | `pos_sale_tenant_recipe_bom_consumption` | `20261203140622_pos_sale_tenant_recipe_bom_consumption.sql` | `b5329a4a590e79852c3e2d80a2aae08e1e0b2b88` | staging |
| `20261203140629` | `pos_cash_preallocated_tender_finalization` | `20261203140629_pos_cash_preallocated_tender_finalization.sql` | `6770bef0462f2f451aba4ccbea88953e4c03f3bc` | staging |
| `20261203183856` | `audited_tenant_membership_permissions` | `20261203183856_audited_tenant_membership_permissions.sql` | `a4a9d6ae179723a2a212d722b8b5ec88969e2466` | staging |
| `20261204151154` | `pos_historical_cash_tender_backfill_atomic` | `20261204151154_pos_historical_cash_tender_backfill_atomic.sql` | `7e439032c43c2415c30e8176a78f4f4a7d6f6927` | staging |
| `20261204170000` | `20261204170000_pos_historical_cash_shift_snapshot_atomic` | `20261204170000_pos_historical_cash_shift_snapshot_atomic.sql` | `1c2e67628f84420d12d2a4e0605101073fff6551` | staging |
| `20261204171235` | `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed` | `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql` | `915dc92b1cc241eba867ccb931ecab67669d25a0` | staging |
| `20261204173137` | `20261204173137_finance_prior_period_adjustment_approval_and_posting` | `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql` | `25f47c726f4c6d2ae0a02346c06194672fe7945a` | staging |
| `20261204194610` | `20261204194610_enforce_historical_cash_materiality_at_posting` | `20261204194610_enforce_historical_cash_materiality_at_posting.sql` | `40c35a8fca112775c670103d965ca06c93feceb3` | staging |
| `20261206063012` | `procurement_po_approval` | `20261206063012_procurement_po_approval.sql` | `30ef086d776352f76eaf9776001f91d90e2e0b6b` | staging |
| `20261206070554` | `hr_employee_onboarding_atomic` | `20261206070554_hr_employee_onboarding_atomic.sql` | `4a71e806af8e86cf428378e374927581f96ff777` | staging |
| `20261206070601` | `pos_sale_fulfillment_transition_atomic` | `20261206070601_pos_sale_fulfillment_transition_atomic.sql` | `96620613d475578718be2679f59d22bee166c3f8` | staging |
| `20261207124419` | `production_floor_finished_goods_separation` | `20261207124419_production_floor_finished_goods_separation.sql` | `8ec3049f9cd2688cffa1110c58e6a922d7ea8725` | staging |
| `20261207125258` | `finished_goods_ledger_service_role_acl` | `20261207125258_finished_goods_ledger_service_role_acl.sql` | `43257d4aced48aea66b25424adc2762b4b9e9945` | staging |
| `20261208140055` | `finished_goods_foreign_key_indexes` | `20261208140055_finished_goods_foreign_key_indexes.sql` | `6589eb944b85e39376cff8372f539268ce889f6a` | staging |
| `20261208141147` | `customer_price_policy_quantity_tiers` | `20261208141147_customer_price_policy_quantity_tiers.sql` | `d1aaf4ead5657cae3a21afb7c7a4b18b7ccb8ca1` | staging |
| `20261208141158` | `reseller_h2_cutoff_guard` | `20261208141158_reseller_h2_cutoff_guard.sql` | `6b2ce026be134087401db7ee9af66b0d175d83e2` | staging |
| `20261208141428` | `reseller_sales_order_aggregate` | `20261208141428_reseller_sales_order_aggregate.sql` | `ad1b83fc8d3c1a8605cbc013a2bf4f1eac88ee74` | staging |
| `20261208144423` | `public_checkout_owner_price_snapshot` | `20261208144423_public_checkout_owner_price_snapshot.sql` | `b8fff9ba12cb1b25680d5541dd75e18fb7444597` | staging |
| `20261209182140` | `delivery_proof_private_bucket` | `20261209182140_delivery_proof_private_bucket.sql` | `52ea5e39200208fe61c45c327a3de5dc98fcde68` | staging |
| `20261210132610` | `branch_manager_remove_finance_permission` | `20261210132610_branch_manager_remove_finance_permission.sql` | `4cbf95ceb77aba1cfd89895ca774d56ef8c33890` | staging |
| `20261210140511` | `owner_audited_existing_branch_manager_provisioning` | `20261210140511_owner_audited_existing_branch_manager_provisioning.sql` | `003652a171e7e8f8fb1f29378a50959eb1a548a1` | staging |
| `20261210172847` | `retire_legacy_staging_tenant_branch_labels` | `20261210172847_retire_legacy_staging_tenant_branch_labels.sql` | `8ad021d17caf9987d33fd00ca36f69b4bc2baf28` | staging |
| `20261211002331` | `hr_job_position_head_office_onboarding` | `20261211002331_hr_job_position_head_office_onboarding.sql` | `070a7af8d74e3c43deb40f36eba0645245b704de` | staging |
| `20261212063325` | `20261211220000_procurement_supplier_invoice_intake` | `20261212063325_20261211220000_procurement_supplier_invoice_intake.sql` | `904c3cf795cd6955ce01671b684e8a81ef494bfd` | PR #279 / forward procurement |
| `20261212063328` | `20261211220100_procurement_supplier_three_way_ap` | `20261212063328_20261211220100_procurement_supplier_three_way_ap.sql` | `8c7faea80c5c173f0aae8c34b7631e7de8c2cddb` | PR #279 / forward procurement |
| `20261212063330` | `20261211220200_procurement_supplier_payment_settlement` | `20261212063330_20261211220200_procurement_supplier_payment_settlement.sql` | `b37e49f3eaeeb46463f5539aa2bc76e3d378a37a` | PR #279 / forward procurement |
| `20261212063333` | `20261211220300_pos_historical_cash_finance_approval_gate` | `20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql` | `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` | staging |
| `20261212063335` | `20261212100000_procurement_ap_tenant_scoped_coa` | `20261212063335_20261212100000_procurement_ap_tenant_scoped_coa.sql` | `3a266a61a01abe62432cdd49eefaa78c8073275d` | PR #279 / forward procurement |
| `20261212070155` | `procurement_ap_owner_mapping_approver` | `20261212070155_procurement_ap_owner_mapping_approver.sql` | `b2849742a31b9fc45a87c5530e5c624f0dbdd2a1` | PR #279 / forward procurement |
| `20261212164649` | `20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc` | `20261212164649_20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc.sql` | `6248b674eb90fe8abb0d5e3e208fb3d715804684` | PR #289 / canonical owner |
| `20261212190957` | `security_grant_and_definer_hardening` | `20261212190957_security_grant_and_definer_hardening.sql` | `457d17095c369095ef6d508760bc8917b2345131` | staging |
| `20261212191158` | `stock_service_definer_search_path_hardening` | `20261212191158_stock_service_definer_search_path_hardening.sql` | `323b25fcd338d697f501668a47406b2a3819f624` | staging |
| `20261212192430` | `canonical_tenant_display_names` | `20261212192430_canonical_tenant_display_names.sql` | `f40dbbe4734277e8b15d5caa4b75c74c98d07694` | PR #291 / tenant naming |

## Safety and disposition

- Do not edit `supabase_migrations.schema_migrations`.
- Do not reapply any of these 145 applied versions.
- Do not close PR #279, #289, or #291 until their unique source files, tests, workflows, and dependencies are physically integrated and proven.
- The seven source files above must be ported into their canonical domain owners using normal reviewed PR commits; this report does not itself perform that integration.
- Exact-head disposable replay and pgTAP remain required before any merge.


## 2026-12-16 staging parity refresh

Observed Staging HEAD: `7cf4d5fcdba990d1aea8d3d984037bc827e5fb1c`. Database history contains 157 applied versions; the Git tree contains 155 source files. No source version is currently unapplied and no duplicate source prefix exists. Applied versions 20261212164649 and 20261212192430 are missing source filenames in Staging. This governance port restores their exact historical source blobs without reapplying either migration. Final source/history parity must be rechecked after merge.
