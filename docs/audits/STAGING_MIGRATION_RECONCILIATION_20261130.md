# Staging migration reconciliation manifest

- Snapshot: 2026-11-30 (staging read-only; source branch refreshed after recovery)
- Repository: `dlice8888/dlice-landing-page`
- PR branch: `feat/hq-manual-payment-pos-20261130`
- Inventory snapshot source head: `b85d4a22a1fca8e1e92e14da4caca2afde7e73ab`
- Latest exact-head validation at the time of this update: `ba4df488b8dc1be4ee03c9ca485c66306df61a1d` (9/9 workflows PASS; see exact-head evidence below)
- Current documentation follow-up: staging migration execution runbook added; this is documentation-only and does not authorize staging changes.
- Legacy Midtrans evidence register: `docs/audits/MIDTRANS_LEGACY_DISPOSITION_20261130.md`
- Historical recovery source branch: `feat/executive-pos-order-workflows-20261128`
- Staging project: `higoadrzxnhzbbwhdbmh`
- Source SQL files: **112**
- Staging history rows: **111**
- Exact timestamp/version matches: **94**
- Source alias files without exact timestamp: **14** (all 14 now content-verified)
- Staging history alias versions: **17** (all 17 exact SQL matches across 14 source files; 3 duplicate history versions)
- Source-only migrations not present in staging history: **4**
- Unmatched staging-only history versions: **0**

## Decision rules

1. Timestamp equality and migration name are identity evidence, not by themselves proof of SQL/schema equivalence.
2. The remote `supabase_migrations.schema_migrations.statements[1]` value is the applied SQL evidence. Compare its exact bytes with the repository source file; do not infer applied SQL from current catalog objects. Git blob SHA identifies the repository copy.
3. Current schema objects prove present state only. They cannot reconstruct intermediate DDL, dropped statements, transaction boundaries or exact applied bytes.
4. Never infer SQL from a migration name, draft file, current schema, or a function signature.
5. No remote history update, migration application, `db push`, Edge deploy, or production action is authorized by this manifest.

## Recovery of the two former staging-only migrations

Both original migration files have been recovered. Their SQL was compared with the actual `schema_migrations.statements[1]` value; Order Management now matches the applied statement byte-for-byte, and Refund Request already matched byte-for-byte. Their original filenames preserve the staging-applied version prefix.

| Staging version | Recorded name | Recovered source file | Git blob SHA | Bytes | Recovery |
|---|---|---|---|---:|---|
| `20261129104922` | `20261129100000_order_management_workflows` | `supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql` | `5de2bdcb9606ab587f774057220f9419c8f43af6` | 75,201 | <badge color="success">EXACT SQL MATCH</badge> |
| `20261129104925` | `20261129153000_refund_request_atomic` | `supabase/migrations/20261129104925_20261129153000_refund_request_atomic.sql` | `3bc9c0edae7dc056f0f6f85d288d0467c20e233b` | 13,975 | <badge color="success">EXACT SQL MATCH</badge> |

### Source and dependency evidence

**Order Management migration**
- Contains 12 new relations: `branch_operating_hours`, `branch_operating_exceptions`, `branch_service_areas`, `branch_capacity_slots`, `order_branch_routing_decisions`, `order_timeline_events`, `order_cancellation_requests`, `order_refund_requests`, `order_notification_preferences`, `order_notification_outbox`, `order_notification_attempts`, and `order_business_number_sequences`.
- Contains 15 function definitions, including `create_order_with_reservations`, `list_unified_order_queue`, `generate_business_order_number`, `append_order_timeline_event`, `cancel_order_with_compensations`, `quote_order_availability`, `reserve_order_branch`, and `release_order_branch_capacity`.
- Declares explicit dependencies on staging-version migrations `20261129104908` (POS shift/cash branch authorization) and `20261129104911` (atomic order state transition).
- GitHub blob SHA is recorded above; source branch copy is exact, not reconstructed from the DESIGN DRAFT.

**Refund Atomic migration**
- Alters `pos_sales` payment-status constraints and `refund_records` idempotency/fingerprint columns.
- Defines `erp_guard_refund_amount` and `erp_create_refund_request_atomic`.
- Adds `refund_records_request_idempotency_idx` and revokes public/anon/authenticated execution before granting service_role.
- File has explicit BEGIN/COMMIT transaction boundaries.
- GitHub blob SHA is recorded above; source branch copy is exact, not synthesized from current refund tables.

## SQL/schema verification still required

The historical source recovery is complete, but it is not proof that the current disposable replay succeeds or that every surviving staging object matches the source result. Required catalog comparison includes:
- relation columns, types, nullability, defaults and generated/identity properties;
- PK/FK/check/unique constraints and indexes;
- trigger definitions and enabled state;
- full function definitions, volatility, security mode, search_path and EXECUTE ACL matrix;
- RLS enabled/forced state and complete policy expressions;
- extensions and dependencies;
- tenant/branch scope and immutable ledger invariants.

The Order migration's declared dependency versions must be present before it in replay order. The recovered Refund Atomic migration must replay after its base POS/refund schema and before later refund hardening/compensation migrations. Do not reorder to satisfy a test; resolve dependency failures at source.

## Source migration matrix

| Source version | Source file | Git blob SHA (source provenance) | Staging history entry | Classification |
|---|---|---|---|---|
| `20261017183506` | `20261017183506_initial_dlice_ordering_schema.sql` | `4e3845519222a225503a8671d6b10f63327feb83` | `20261017183506` / `initial_dlice_ordering_schema` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183509` | `20261017183509_index_ordering_foreign_keys.sql` | `7069c9f2034c3838977afd8d442392667f711a90` | `20261017183509` / `index_ordering_foreign_keys` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183535` | `20261017183535_atomic_checkout_and_private_payment_proofs.sql` | `d6c88a9ce8fb7bc3ff4a3b081654a0ccf09d7bbf` | `20261017183535` / `atomic_checkout_and_private_payment_proofs` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183537` | `20261017183537_seed_dlice_catalog.sql` | `be2610386c29ec49f0f244cdd7cc43be942d12dd` | `20261017183537` / `seed_dlice_catalog` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183540` | `20261017183540_admin_role_permissions.sql` | `271797e37de639e8d9a116979a99e1adaf7ae881` | `20261017183540` / `admin_role_permissions` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183542` | `20261017183542_product_catalog_storage.sql` | `cb17e408a5e50a18faf3fdb78492551a909d62ab` | `20261017183542` / `product_catalog_storage` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017184921` | `20261017184921_admin_username_accounts.sql` | `8e635e90a8aeef6991d0dbc56fdbdc9d25936a60` | `20261017184921` / `admin_username_accounts` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017205317` | `20261017205317_receipt_payment_notification_gates.sql` | `46a4224559d6b86d2c77549aea79ddafd56ba046` | `20261017205317` / `receipt_payment_notification_gates` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017205718` | `20261017205718_payment_assets_and_settings_seed.sql` | `b3f662993cc098ee6499d5485b9ce7511dfc7648` | `20261017205718` / `payment_assets_and_settings_seed` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019183939` | `20261019183939_add_free_rate_limiting.sql` | `d790435727b89da257eeddd5ea00c6b507cd2a4d` | `20261019183939` / `add_free_rate_limiting` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019184047` | `20261019184047_add_privacy_preserving_funnel_metrics.sql` | `6191d03f50b4834834c94a9e1f8bd5327e80d662` | `20261019184047` / `add_privacy_preserving_funnel_metrics` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019185240` | `20261019185240_atomic_payment_verification.sql` | `28e4d8e0cbfd650deb55a62da3815b04f36bb821` | `20261019185240` / `atomic_payment_verification` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019185629` | `20261019185629_atomic_operational_status_changes.sql` | `af8259a093d1d312742df8169f97cad8ae43aa9e` | `20261019185629` / `atomic_operational_status_changes` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020160307` | `20261020160307_lock_internal_table_rls.sql` | `a4abf5f1226be379f19ffb402db6c82a3e57f6d3` | `20261020160307` / `lock_internal_table_rls` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020171825` | `20261020171825_safe_operational_retention_and_rpc_acl.sql` | `0a0a2fe8a72f696fc42f9b2ed25b054dd2b4cd56` | `20261020171825` / `safe_operational_retention_and_rpc_acl` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020185740` | `20261020185740_align_product_copy_and_prices.sql` | `de0e6d18c2f8605a3e7302eeb23b4a5dac915d81` | `20261020185740` / `align_product_copy_and_prices` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020193327` | `20261020193327_multi_branch_pos_erp_foundation.sql` | `b5c6bb6b65aa49aad2ac28b42a3839ec01e88436` | `20261020193327` / `multi_branch_pos_erp_foundation` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020193920` | `20261020193920_index_erp_foreign_keys.sql` | `0dde14b4d5c457093edb78f1d05558b4d0c8c1aa` | `20261020193920` / `index_erp_foreign_keys` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020194817` | `20261020194817_order_fulfillment_production_finance_controls.sql` | `ce0e70333e4de5cecd8eed68533969f81f1e91e3` | `20261020194817` / `order_fulfillment_production_finance_controls` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020195004` | `20261020195004_atomic_purchase_receiving_and_production_consumption.sql` | `fa1ae70ed73611c1dedf8d4c13d1d925df6aa166` | `20261020195004` / `atomic_purchase_receiving_and_production_consumption` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201601` | `20261020201601_branch_routed_online_checkout_capacity.sql` | `3ec84618244306ed5097409769872288c096867b` | `20261020201601` / `branch_routed_online_checkout_capacity` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201654` | `20261020201654_finance_refund_settlement_and_period_guards.sql` | `688249d534bbd795739c744f9add490d0775690c` | `20261020201654` / `finance_refund_settlement_and_period_guards` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201715` | `20261020201715_branch_capacity_on_order_edits.sql` | `0f865eb7a98ab17181f4c64028065a8203adbc70` | `20261020201715` / `branch_capacity_on_order_edits` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201812` | `20261020201812_atomic_payment_settlement_matching.sql` | `0c3346e1c736e9e7c747463975037db9fe50d070` | `20261020201812` / `atomic_payment_settlement_matching` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202158` | `20261020202158_immutable_final_refund_records.sql` | `1f2b98779e24f744fba05bc7de4d8d719a4b7477` | `20261020202158` / `immutable_final_refund_records` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202449` | `20261020202449_settlement_match_only_paid_payments.sql` | `ce7b3ef09a6bf2d101f11249048e3e9aed54c2ad` | `20261020202449` / `settlement_match_only_paid_payments` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202805` | `20261020202805_refund_guard_all_updates.sql` | `f306122c8b67f7fe0dbe623de970a541bf6ddc8d` | `20261020202805` / `refund_guard_all_updates` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202830` | `20261020202830_atomic_recipe_version_activation.sql` | `a24065edc9e7f15d7e70ad48c75e4b2fc1deed5a` | `20261020202830` / `atomic_recipe_version_activation` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202841` | `20261020202841_deterministic_production_stock_lock_order.sql` | `2a1db436ca7b1415ce062873975f37398d9dbff8` | `20261020202841` / `deterministic_production_stock_lock_order` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021150339` | `20261021150339_deny_direct_client_access_on_internal_tables.sql` | `0b66980e2fded9b04bc4ce99bb80de7f87e84996` | `20261021150339` / `deny_direct_client_access_on_internal_tables` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021151246` | `20261021151246_branch_timezone_checkout_cutoff.sql` | `7df15f5295304fb33a6b03ad2766b4f0e65e7835` | `20261021151246` / `branch_timezone_checkout_cutoff` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021151524` | `20261021151524_index_remaining_erp_foreign_keys.sql` | `6a71ecbe6dd5f5444d06934340495a678739758b` | `20261021151524` / `index_remaining_erp_foreign_keys` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021182634` | `20261021182634_branch_operation_checklists.sql` | `cefba7e4f32d581aaf9bbddc31e3d46ce9cfb6c1` | `20261021182634` / `branch_operation_checklists` | EXACT_VERSION_SOURCE_PRESENT |
| `20261022124132` | `20261022124132_stock_transfers_and_counts.sql` | `3a7e31b55d109d2fc53f5346c09a61d7fc0d36f4` | `20261022124132` / `stock_transfers_and_counts` | EXACT_VERSION_SOURCE_PRESENT |
| `20261022130135` | `20261022130135_stock_transfer_approval_pick_reconcile.sql` | `dbf1ceab58d41f7f2c6a110acd4a2037a6c307f8` | `20261022130135` / `stock_transfer_approval_pick_reconcile` | EXACT_VERSION_SOURCE_PRESENT |
| `20261022140302` | `20261022140302_add_missing_fk_supporting_indexes.sql` | `bf3fa4bd0f0709156a44a60a9184a5b0742adefa` | `20261022140302` / `add_missing_fk_supporting_indexes` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023003006` | `20261023003006_revoke_direct_client_access_stock_workflows.sql` | `1a2f93f560b35d1cf66632748ff1d6ed1f5d7852` | `20261023003006` / `revoke_direct_client_access_stock_workflows` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023160257` | `20261023160257_purchase_requisitions.sql` | `1841aa7c879444f1fe980a18cc9c9dae5f946aa3` | `20261023160257` / `purchase_requisitions` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023160440` | `20261023160440_purchase_requisition_conversion_index.sql` | `1c3063d0d4221c99e620ff425e8e150a47ad875e` | `20261023160440` / `purchase_requisition_conversion_index` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023175347` | `20261023175347_kitchen_kds_idempotency_modifiers.sql` | `2c7bca9a98c99463e838d8011912e256c64afdb7` | `20261023175347` / `kitchen_kds_idempotency_modifiers` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023175514` | `20261023175514_tenant_branch_platform_foundation.sql` | `4df7c93aa13538b80bacf4f5ae86cbde71369960` | `20261023175514` / `tenant_branch_platform_foundation` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023175946` | `20261023175946_tenant_branch_integrity_constraints.sql` | `9fda93c40b3326c5a7b26df94a8f9ad7fe267a4e` | `20261023175946` / `tenant_branch_integrity_constraints` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023180455` | `20261023180455_kds_pos_deferred_dispatch.sql` | `9038001cdbcb354d4db9b0e1e64405d63e2487ff` | `20261023180455` / `kds_pos_deferred_dispatch` | EXACT_VERSION_SOURCE_PRESENT |
| `20261025115812` | `20261025115812_fix_pos_idempotency_digest_schema.sql` | `0057f56ed38d8f3949faf5bcfb005d2062d6835e` | `20261025115812` / `fix_pos_idempotency_digest_schema` | EXACT_VERSION_SOURCE_PRESENT |
| `20261027112330` | `20261027112330_explicit_deny_policies_server_only_tables.sql` | `1d94405da9e4d68f1e758c46435f97c9e7ce8d9f` | `20261027112330` / `explicit_deny_policies_server_only_tables` | EXACT_VERSION_SOURCE_PRESENT |
| `20261027140145` | `20261027140145_revoke_client_execute_on_trigger_only_functions.sql` | `05de44f74943065ee52bcb19780f8b3c071bc9e8` | `20261027140145` / `revoke_client_execute_on_trigger_only_functions` | EXACT_VERSION_SOURCE_PRESENT |
| `20261118165519` | `20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql` | `1ccd71f1df67eccae42e43e260fe601e9e8c36a5` | `20261118165519` / `20261118193000_revoke_public_stock_workflow_rpc_execute` | EXACT_VERSION_SOURCE_PRESENT |
| `20261119155309` | `20261119155309_add_branch_worker_profile_role.sql` | `0fe9ebcf658b5161e79fa786ad698cd20669d111` | `20261119155309` / `add_branch_worker_profile_role` | EXACT_VERSION_SOURCE_PRESENT |
| `20261119182606` | `20261119182606_revoke_default_public_function_execute.sql` | `c5dfaa8d7fc84e9b827e29b020715345ceb04994` | `20261119182606` / `revoke_default_public_function_execute` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121018` | `20261124121018_atomic_owner_and_tenant_bootstrap.sql` | `a1a47ed164d5478f949aaf4bc5c5dfcd3b355f73` | `20261124121018` / `atomic_owner_and_tenant_bootstrap` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121026` | `20261124121026_command_center_summary.sql` | `920955e894434941d9d80b01870dfcdba8c42bc3` | `20261124121026` / `command_center_summary` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121032` | `20261124121032_atomic_branch_checklist_audit.sql` | `c81e640e260803ce1961d2ecbbf59f8f0c3623a0` | `20261124121032` / `atomic_branch_checklist_audit` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121039` | `20261124121039_harden_owner_metadata_boolean.sql` | `5b9d0374288ee309c0b24b486e719508af4fd14c` | `20261124121039` / `harden_owner_metadata_boolean` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121046` | `20261124121046_enforce_same_tenant_stock_transfers.sql` | `17141395c6dde1a4ae56d6b5784740ebea115451` | `20261124121046` / `enforce_same_tenant_stock_transfers` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121053` | `20261124121053_atomic_admin_permission_audit.sql` | `e76e52d4270e0a828212ad1e4e67f28f4463c5d2` | `20261124121053` / `atomic_admin_permission_audit` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121059` | `20261124121059_add_fk_covering_indexes.sql` | `218db345468c9e26fa67966b5261cc4803f28cd4` | `20261124121059` / `add_fk_covering_indexes` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121105` | `20261124121105_atomic_tenant_invite_lifecycle.sql` | `faa9bca2661ac8cb4c5e83710c3b3a5fd7864cbc` | `20261124121105` / `atomic_tenant_invite_lifecycle` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121111` | `20261124121111_remove_redundant_zero_scan_indexes.sql` | `51dd306c3da674326bf12ef1b0edec5f13ab7963` | `20261124121111` / `remove_redundant_zero_scan_indexes` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121118` | `20261124121118_atomic_admin_profile_mutation_audit.sql` | `8bacc8423278dba80bcb287913e228df1669898a` | `20261124121118` / `atomic_admin_profile_mutation_audit` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121124` | `20261124121124_atomic_branch_assignment_audit.sql` | `6e59dae7adeb961ba5a2925a30df8a4890602d81` | `20261124121124` / `atomic_branch_assignment_audit` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121515` | `20261124121515_index_branch_operation_checklist_updated_by.sql` | `0cf042f9134f357837b4ffade4536f420d123ea9` | `20261124121515` / `index_branch_operation_checklist_updated_by` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124134101` | `20261124134101_20261124193500_pos_checkout_lifecycle.sql` | `572c3ed6ba4db7c94d8a5f78de8d76de4d5bd95c` | `20261124134101` / `20261124193500_pos_checkout_lifecycle` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124134222` | `20261124134222_pos_checkout_fk_supporting_indexes.sql` | `117aa384c2d8af2b15cdbc381d9dc87a977d74ef` | `20261124134222` / `pos_checkout_fk_supporting_indexes` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128025950` | `20261128025950_20261126192455_crm_loyalty_financial_close.sql` | `9c09d6b697224592cffb50a8c4d6235f3722052a` | `20261128025950` / `20261126192455_crm_loyalty_financial_close` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030011` | `20261128030011_20261126192458_hr_workforce_payroll_finance.sql` | `4b1acff0915f25eafcb26b9fbcd088def34a3465` | `20261128030011` / `20261126192458_hr_workforce_payroll_finance` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030020` | `20261128030020_20261126192501_delivery_fulfillment_provider.sql` | `4da7ae1346267096316c225d3de5e50ef076cad6` | `20261128030020` / `20261126192501_delivery_fulfillment_provider` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030021` | `20261128030021_20261126192504_franchise_expansion.sql` | `604495ccee6632c909406b0982bf1c41b2bd6a88` | `20261128030021` / `20261126192504_franchise_expansion` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030024` | `20261128030024_20261126192506_procurement_supplier.sql` | `8d245dcce4adb394e69f787f268a4be246d778cb` | `20261128030024` / `20261126192506_procurement_supplier` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030026` | `20261128030026_20261126192509_bi_analytics.sql` | `739529bc16cc6e4a3f005e818be66524f67ce20f` | `20261128030026` / `20261126192509_bi_analytics` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030028` | `20261128030028_20261126192512_saas_tenant_billing.sql` | `4f10fa96bb8d39c360588238ee805f8930038a8e` | `20261128030028` / `20261126192512_saas_tenant_billing` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030031` | `20261128030031_20261126192514_executive_command_center.sql` | `aec50090e33d26d67e2c76001617cf0ae18a8164` | `20261128030031` / `20261126192514_executive_command_center` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030033` | `20261128030033_20261128024514_branch_operations_persistence.sql` | `b86872403aa70a65e46d7a2c5e785ef6e0ee77cc` | `20261128030033` / `20261128024514_branch_operations_persistence` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128083515` | `20261128083515_revoke_service_role_receipt_trigger_execute.sql` | `2da48ce2d793457b39e04e898c9a9555b3a7875f` | `20261128083515` / `revoke_service_role_receipt_trigger_execute` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128101500` | `20261128101500_executive_sales_monitor.sql` | `58ef1c259ce1dc4f5864b9402c05b6d6b284a707` | `20261129104905` / `20261128101500_executive_sales_monitor` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261128102000` | `20261128102000_executive_approval_center.sql` | `2718f27ac73cb9adcb9afc222f8a7c03425a7674` | `20261129104739` / `20261128102000_executive_approval_center` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261128103000` | `20261128103000_pos_shift_cash_workflow.sql` | `18f2ab2bef55ca01aa4833b28b6e65e4af9d397f` | `20261129104908` / `20261128103000_pos_shift_cash_workflow` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261128103500` | `20261128103500_order_state_transition_atomic.sql` | `522d5b0e68c0e8e556ef5ec64832f6877ca4f37d` | `20261129104911` / `20261128103500_order_state_transition_atomic` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261128104000` | `20261128104000_pos_sale_fulfillment_types.sql` | `499ac1ec9480dad0f89967ceacfe3b1e0e31a2c1` | `20261129104914` / `20261128104000_pos_sale_fulfillment_types` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129050000` | `20261129050000_menu_recipe_workflows.sql` | `abffa343058a48c07e722dbb12f172540aed28a4` | `20261129104916` / `20261129050000_menu_recipe_workflows` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129051000` | `20261129051000_kitchen_production_workflows.sql` | `c60994be66b77b9e8c32f38869ac61e701d2ca45` | `20261129104919` / `20261129051000_kitchen_production_workflows` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104922` | `20261129104922_20261129100000_order_management_workflows.sql` | `5de2bdcb9606ab587f774057220f9419c8f43af6` | `20261129104922` / `20261129100000_order_management_workflows` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129104925` | `20261129104925_20261129153000_refund_request_atomic.sql` | `3bc9c0edae7dc056f0f6f85d288d0467c20e233b` | `20261129104925` / `20261129153000_refund_request_atomic` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129133000` | `20261129133000_pos_single_cash_tender_allocation.sql` | `d0d65927fd3154a58f5997a5fc1043faeb8571d9` | — | SOURCE_ONLY_NO_HISTORY_MATCH |
| `20261129144343` | `20261129144343_tenant_account_type_hq_authority.sql` | `4763c9af53011a76583cf857af86a9af6ea0272e` | `20261129144343` / `tenant_account_type_hq_authority` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129144700` | `20261129144700_tenant_account_type_actor_fk_index.sql` | `e8643c4bb618c8384a3beb36d20f5b4fe137881f` | `20261129144700` / `tenant_account_type_actor_fk_index` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145201` | `20261129145201_pos_payment_intent_midtrans_event_atomic.sql` | `a00c8a4de33cfae2e44c285a0210ebe649e04e8f` | `20261129145201` / `pos_payment_intent_midtrans_event_atomic` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145243` | `20261129145243_pos_midtrans_event_guard_and_receipt_snapshot_fix.sql` | `1123978aa263b991c870572aaa7bf096cdfee6e8` | `20261129145243` / `pos_midtrans_event_guard_and_receipt_snapshot_fix` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145439` | `20261129145439_pos_reseller_manual_approval_and_tender_atomic.sql` | `77bd5bd5dc3f0b66f87d12628af7b573dc94d1a8` | `20261129145439` / `pos_reseller_manual_approval_and_tender_atomic` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145823` | `20261129145823_pos_midtrans_duplicate_success_guard.sql` | `855cce1c90b15a2a3fa6de108feffa72debbddc8` | `20261129145823` / `pos_midtrans_duplicate_success_guard` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129150019` | `20261129150019_pos_payment_ledger_fk_indexes.sql` | `658910dbebeaa65cab2bcdb67568730f04681b2f` | `20261129150019` / `pos_payment_ledger_fk_indexes` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129150426` | `20261129150426_pos_manual_proof_object_validation.sql` | `cd1784d377c2e3216d3c3f74fce3b2ef168267a9` | `20261129150426` / `pos_manual_proof_object_validation` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129150921` | `20261129150921_pos_midtrans_settlement_finance_reconciliation.sql` | `0f89c8462046c8e53b6a63fb5ab904cb9b13e99f` | `20261129150921` / `pos_midtrans_settlement_finance_reconciliation` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151238` | `20261129151238_pos_refund_void_compensation_atomic.sql` | `a3a7377b10b2bacf91e96cc85f223b7fca9dc74d` | `20261129151238` / `pos_refund_void_compensation_atomic` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151338` | `20261129151338_pos_refund_ledger_immutability_and_limits.sql` | `ac1f03012c05773e9d25dec67fc377a9deb96f35` | `20261129151338` / `pos_refund_ledger_immutability_and_limits` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151410` | `20261129151410_pos_payment_success_dispatch_kds.sql` | `0daad932c98293d2b608d98b1502c107e5aa60c9` | `20261129151410` / `pos_payment_success_dispatch_kds` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151614` | `20261129151614_pos_refund_requires_verified_tender.sql` | `a46c47177f37c4b66c99b03957797a51f1973144` | `20261129151614` / `pos_refund_requires_verified_tender` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129152426` | `20261129152426_pos_midtrans_snap_transaction_persistence.sql` | `a2c821de8fda9145b24e804bd72125291bec217a` | `20261129152426` / `pos_midtrans_snap_transaction_persistence` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129152910` | `20261129152910_pos_refund_approval_version_and_claim_context.sql` | `70014141d3d94ef7f0d4d35a5e81ca139b693a2e` | `20261129152910` / `pos_refund_approval_version_and_claim_context` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129153253` | `20261129153253_pos_reseller_hq_payment_instructions.sql` | `6bc4baa22546e495a53043669e1555da2da8b464` | `20261129153253` / `pos_reseller_hq_payment_instructions` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129153402` | `20261129153402_pos_reseller_payment_instruction_vault_publish.sql` | `373459933183f13d787c0a1cb9fdb6a860e8ac62` | `20261129153402` / `pos_reseller_payment_instruction_vault_publish` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129153600` | `20261129153600_pos_manual_approval_atomic_tender_finalize.sql` | `622999519057e4d563faf9faa44e4cb473e57b52` | `20261129163650` / `pos_manual_approval_atomic_tender_finalize` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129165134` | `20261129165134_pos_unified_manual_midtrans_settlement_reconciliation.sql` | `5945cb8b900ecaa9aa84abacf0159746ecf01908` | `20261129165134` / `pos_unified_manual_midtrans_settlement_reconciliation` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129165214` | `20261129165214_pos_settlement_actor_authorization_null_guard.sql` | `fbc2a169798483c08bc3f142f064c6178b461e55` | `20261129165214` / `pos_settlement_actor_authorization_null_guard` | EXACT_VERSION_SOURCE_PRESENT |
| `20261130102000` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` | `20261129171431` / `pos_cash_tender_receipt_finance_finalization`<br>`20261129172425` / `20261130102000_pos_cash_tender_receipt_finance_finalization` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261130102500` | `20261130102500_kds_ticket_item_tenant_scope.sql` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` | `20261129171529` / `kds_ticket_item_tenant_scope`<br>`20261129172429` / `20261130102500_kds_ticket_item_tenant_scope` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261130103000` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` | `20261129172109` / `admin_profile_audited_security_definer_owner_guard`<br>`20261129172431` / `20261130103000_admin_profile_audited_security_definer_owner_guard` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261130110000` | `20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `0b7236e8ff2843f93e14ef97d10649d62b534539` | `20261129172434` / `20261130110000_tenant_invite_auth_lookup_security_definer` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261130120000` | `20261130120000_crm_customer_segmentation_atomic.sql` | `516f6ea0dc61e0ff84134f1a6765678ae42153a9` | `20261129190914` / `crm_customer_segmentation_atomic` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261130121000` | `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | `d0d0423e64be5008a9b8b194e8846f5aeadda89b` | `20261129191152` / `pos_midtrans_snap_v4_redirect_allowlist` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261130121101` | `20261130121101_pos_hq_manual_payment_cross_tenant.sql` | `a5b296f7d03005cdc340fff535f73e97a2df66a0` | — | SOURCE_ONLY_NO_HISTORY_MATCH |
| `20261130121102` | `20261130121102_harden_owner_branch_assignment_json_boolean.sql` | `5e9da8de51648ad06d663a67972586956cf03195` | — | SOURCE_ONLY_NO_HISTORY_MATCH |
| `20261130121103` | `20261130121103_pos_cash_tender_single_atomic_finalize.sql` | `49e3fc3695461c6e6245c1b5edb4dde6389159a8` | — | SOURCE_ONLY_NO_HISTORY_MATCH |

## Staging history matrix

| Staging version | Recorded name | Source file | Classification |
|---|---|---|---|
| `20261017183506` | `initial_dlice_ordering_schema` | `20261017183506_initial_dlice_ordering_schema.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183509` | `index_ordering_foreign_keys` | `20261017183509_index_ordering_foreign_keys.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183535` | `atomic_checkout_and_private_payment_proofs` | `20261017183535_atomic_checkout_and_private_payment_proofs.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183537` | `seed_dlice_catalog` | `20261017183537_seed_dlice_catalog.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183540` | `admin_role_permissions` | `20261017183540_admin_role_permissions.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017183542` | `product_catalog_storage` | `20261017183542_product_catalog_storage.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017184921` | `admin_username_accounts` | `20261017184921_admin_username_accounts.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017205317` | `receipt_payment_notification_gates` | `20261017205317_receipt_payment_notification_gates.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261017205718` | `payment_assets_and_settings_seed` | `20261017205718_payment_assets_and_settings_seed.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019183939` | `add_free_rate_limiting` | `20261019183939_add_free_rate_limiting.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019184047` | `add_privacy_preserving_funnel_metrics` | `20261019184047_add_privacy_preserving_funnel_metrics.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019185240` | `atomic_payment_verification` | `20261019185240_atomic_payment_verification.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261019185629` | `atomic_operational_status_changes` | `20261019185629_atomic_operational_status_changes.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020160307` | `lock_internal_table_rls` | `20261020160307_lock_internal_table_rls.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020171825` | `safe_operational_retention_and_rpc_acl` | `20261020171825_safe_operational_retention_and_rpc_acl.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020185740` | `align_product_copy_and_prices` | `20261020185740_align_product_copy_and_prices.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020193327` | `multi_branch_pos_erp_foundation` | `20261020193327_multi_branch_pos_erp_foundation.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020193920` | `index_erp_foreign_keys` | `20261020193920_index_erp_foreign_keys.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020194817` | `order_fulfillment_production_finance_controls` | `20261020194817_order_fulfillment_production_finance_controls.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020195004` | `atomic_purchase_receiving_and_production_consumption` | `20261020195004_atomic_purchase_receiving_and_production_consumption.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201601` | `branch_routed_online_checkout_capacity` | `20261020201601_branch_routed_online_checkout_capacity.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201654` | `finance_refund_settlement_and_period_guards` | `20261020201654_finance_refund_settlement_and_period_guards.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201715` | `branch_capacity_on_order_edits` | `20261020201715_branch_capacity_on_order_edits.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020201812` | `atomic_payment_settlement_matching` | `20261020201812_atomic_payment_settlement_matching.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202158` | `immutable_final_refund_records` | `20261020202158_immutable_final_refund_records.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202449` | `settlement_match_only_paid_payments` | `20261020202449_settlement_match_only_paid_payments.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202805` | `refund_guard_all_updates` | `20261020202805_refund_guard_all_updates.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202830` | `atomic_recipe_version_activation` | `20261020202830_atomic_recipe_version_activation.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261020202841` | `deterministic_production_stock_lock_order` | `20261020202841_deterministic_production_stock_lock_order.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021150339` | `deny_direct_client_access_on_internal_tables` | `20261021150339_deny_direct_client_access_on_internal_tables.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021151246` | `branch_timezone_checkout_cutoff` | `20261021151246_branch_timezone_checkout_cutoff.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021151524` | `index_remaining_erp_foreign_keys` | `20261021151524_index_remaining_erp_foreign_keys.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261021182634` | `branch_operation_checklists` | `20261021182634_branch_operation_checklists.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261022124132` | `stock_transfers_and_counts` | `20261022124132_stock_transfers_and_counts.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261022130135` | `stock_transfer_approval_pick_reconcile` | `20261022130135_stock_transfer_approval_pick_reconcile.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261022140302` | `add_missing_fk_supporting_indexes` | `20261022140302_add_missing_fk_supporting_indexes.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023003006` | `revoke_direct_client_access_stock_workflows` | `20261023003006_revoke_direct_client_access_stock_workflows.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023160257` | `purchase_requisitions` | `20261023160257_purchase_requisitions.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023160440` | `purchase_requisition_conversion_index` | `20261023160440_purchase_requisition_conversion_index.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023175347` | `kitchen_kds_idempotency_modifiers` | `20261023175347_kitchen_kds_idempotency_modifiers.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023175514` | `tenant_branch_platform_foundation` | `20261023175514_tenant_branch_platform_foundation.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023175946` | `tenant_branch_integrity_constraints` | `20261023175946_tenant_branch_integrity_constraints.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261023180455` | `kds_pos_deferred_dispatch` | `20261023180455_kds_pos_deferred_dispatch.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261025115812` | `fix_pos_idempotency_digest_schema` | `20261025115812_fix_pos_idempotency_digest_schema.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261027112330` | `explicit_deny_policies_server_only_tables` | `20261027112330_explicit_deny_policies_server_only_tables.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261027140145` | `revoke_client_execute_on_trigger_only_functions` | `20261027140145_revoke_client_execute_on_trigger_only_functions.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261118165519` | `20261118193000_revoke_public_stock_workflow_rpc_execute` | `20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261119155309` | `add_branch_worker_profile_role` | `20261119155309_add_branch_worker_profile_role.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261119182606` | `revoke_default_public_function_execute` | `20261119182606_revoke_default_public_function_execute.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121018` | `atomic_owner_and_tenant_bootstrap` | `20261124121018_atomic_owner_and_tenant_bootstrap.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121026` | `command_center_summary` | `20261124121026_command_center_summary.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121032` | `atomic_branch_checklist_audit` | `20261124121032_atomic_branch_checklist_audit.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121039` | `harden_owner_metadata_boolean` | `20261124121039_harden_owner_metadata_boolean.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121046` | `enforce_same_tenant_stock_transfers` | `20261124121046_enforce_same_tenant_stock_transfers.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121053` | `atomic_admin_permission_audit` | `20261124121053_atomic_admin_permission_audit.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121059` | `add_fk_covering_indexes` | `20261124121059_add_fk_covering_indexes.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121105` | `atomic_tenant_invite_lifecycle` | `20261124121105_atomic_tenant_invite_lifecycle.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121111` | `remove_redundant_zero_scan_indexes` | `20261124121111_remove_redundant_zero_scan_indexes.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121118` | `atomic_admin_profile_mutation_audit` | `20261124121118_atomic_admin_profile_mutation_audit.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121124` | `atomic_branch_assignment_audit` | `20261124121124_atomic_branch_assignment_audit.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124121515` | `index_branch_operation_checklist_updated_by` | `20261124121515_index_branch_operation_checklist_updated_by.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124134101` | `20261124193500_pos_checkout_lifecycle` | `20261124134101_20261124193500_pos_checkout_lifecycle.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261124134222` | `pos_checkout_fk_supporting_indexes` | `20261124134222_pos_checkout_fk_supporting_indexes.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128025950` | `20261126192455_crm_loyalty_financial_close` | `20261128025950_20261126192455_crm_loyalty_financial_close.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030011` | `20261126192458_hr_workforce_payroll_finance` | `20261128030011_20261126192458_hr_workforce_payroll_finance.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030020` | `20261126192501_delivery_fulfillment_provider` | `20261128030020_20261126192501_delivery_fulfillment_provider.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030021` | `20261126192504_franchise_expansion` | `20261128030021_20261126192504_franchise_expansion.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030024` | `20261126192506_procurement_supplier` | `20261128030024_20261126192506_procurement_supplier.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030026` | `20261126192509_bi_analytics` | `20261128030026_20261126192509_bi_analytics.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030028` | `20261126192512_saas_tenant_billing` | `20261128030028_20261126192512_saas_tenant_billing.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030031` | `20261126192514_executive_command_center` | `20261128030031_20261126192514_executive_command_center.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128030033` | `20261128024514_branch_operations_persistence` | `20261128030033_20261128024514_branch_operations_persistence.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261128083515` | `revoke_service_role_receipt_trigger_execute` | `20261128083515_revoke_service_role_receipt_trigger_execute.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129104739` | `20261128102000_executive_approval_center` | `20261128102000_executive_approval_center.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104905` | `20261128101500_executive_sales_monitor` | `20261128101500_executive_sales_monitor.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104908` | `20261128103000_pos_shift_cash_workflow` | `20261128103000_pos_shift_cash_workflow.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104911` | `20261128103500_order_state_transition_atomic` | `20261128103500_order_state_transition_atomic.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104914` | `20261128104000_pos_sale_fulfillment_types` | `20261128104000_pos_sale_fulfillment_types.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104916` | `20261129050000_menu_recipe_workflows` | `20261129050000_menu_recipe_workflows.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104919` | `20261129051000_kitchen_production_workflows` | `20261129051000_kitchen_production_workflows.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129104922` | `20261129100000_order_management_workflows` | `20261129104922_20261129100000_order_management_workflows.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129104925` | `20261129153000_refund_request_atomic` | `20261129104925_20261129153000_refund_request_atomic.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129144343` | `tenant_account_type_hq_authority` | `20261129144343_tenant_account_type_hq_authority.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129144700` | `tenant_account_type_actor_fk_index` | `20261129144700_tenant_account_type_actor_fk_index.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145201` | `pos_payment_intent_midtrans_event_atomic` | `20261129145201_pos_payment_intent_midtrans_event_atomic.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145243` | `pos_midtrans_event_guard_and_receipt_snapshot_fix` | `20261129145243_pos_midtrans_event_guard_and_receipt_snapshot_fix.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145439` | `pos_reseller_manual_approval_and_tender_atomic` | `20261129145439_pos_reseller_manual_approval_and_tender_atomic.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129145823` | `pos_midtrans_duplicate_success_guard` | `20261129145823_pos_midtrans_duplicate_success_guard.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129150019` | `pos_payment_ledger_fk_indexes` | `20261129150019_pos_payment_ledger_fk_indexes.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129150426` | `pos_manual_proof_object_validation` | `20261129150426_pos_manual_proof_object_validation.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129150921` | `pos_midtrans_settlement_finance_reconciliation` | `20261129150921_pos_midtrans_settlement_finance_reconciliation.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151238` | `pos_refund_void_compensation_atomic` | `20261129151238_pos_refund_void_compensation_atomic.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151338` | `pos_refund_ledger_immutability_and_limits` | `20261129151338_pos_refund_ledger_immutability_and_limits.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151410` | `pos_payment_success_dispatch_kds` | `20261129151410_pos_payment_success_dispatch_kds.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129151614` | `pos_refund_requires_verified_tender` | `20261129151614_pos_refund_requires_verified_tender.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129152426` | `pos_midtrans_snap_transaction_persistence` | `20261129152426_pos_midtrans_snap_transaction_persistence.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129152910` | `pos_refund_approval_version_and_claim_context` | `20261129152910_pos_refund_approval_version_and_claim_context.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129153253` | `pos_reseller_hq_payment_instructions` | `20261129153253_pos_reseller_hq_payment_instructions.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129153402` | `pos_reseller_payment_instruction_vault_publish` | `20261129153402_pos_reseller_payment_instruction_vault_publish.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129163650` | `pos_manual_approval_atomic_tender_finalize` | `20261129153600_pos_manual_approval_atomic_tender_finalize.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129165134` | `pos_unified_manual_midtrans_settlement_reconciliation` | `20261129165134_pos_unified_manual_midtrans_settlement_reconciliation.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129165214` | `pos_settlement_actor_authorization_null_guard` | `20261129165214_pos_settlement_actor_authorization_null_guard.sql` | EXACT_VERSION_SOURCE_PRESENT |
| `20261129171431` | `pos_cash_tender_receipt_finance_finalization` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129171529` | `kds_ticket_item_tenant_scope` | `20261130102500_kds_ticket_item_tenant_scope.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129172109` | `admin_profile_audited_security_definer_owner_guard` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope` | `20261130102500_kds_ticket_item_tenant_scope.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer` | `20261130110000_tenant_invite_auth_lookup_security_definer.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129190914` | `crm_customer_segmentation_atomic` | `20261130120000_crm_customer_segmentation_atomic.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |
| `20261129191152` | `pos_midtrans_snap_v4_redirect_allowlist` | `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | ALIAS_VERIFIED_EXACT_SQL_MATCH |


## Exact SQL statement verification for the 17 alias history rows

The following compares the complete repository file contents with the actual `statements[1]` string stored by Supabase for each history version. All **17/17** comparisons are exact. The 17 history rows map to 14 unique source files; three later history entries are duplicate/renamed applications of the same exact SQL content.

| Staging version | Source file | Applied SQL MD5 |
|---|---|---|
| `20261129104739` | `20261128102000_executive_approval_center.sql` | `bd75433760ba1938004e8c4a0b97a0ca` |
| `20261129104905` | `20261128101500_executive_sales_monitor.sql` | `6bef1e921f950bc2e074b7cecaa91d37` |
| `20261129104908` | `20261128103000_pos_shift_cash_workflow.sql` | `8ab5962e6736bb1e70398bfe6d380055` |
| `20261129104911` | `20261128103500_order_state_transition_atomic.sql` | `107c20754723c59cb69a96de3bee9ca7` |
| `20261129104914` | `20261128104000_pos_sale_fulfillment_types.sql` | `a9c557a6d783c934e8860215ea362968` |
| `20261129104916` | `20261129050000_menu_recipe_workflows.sql` | `affeb3d7ca446d8762f6574d0013589c` |
| `20261129104919` | `20261129051000_kitchen_production_workflows.sql` | `f21db2840b678ee48b1512a63a9480b8` |
| `20261129163650` | `20261129153600_pos_manual_approval_atomic_tender_finalize.sql` | `4ebb0615f45b29ebf1b8a2d850b2dd06` |
| `20261129171431` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `a5723b6d31b97849b5e0b8de40306738` |
| `20261129171529` | `20261130102500_kds_ticket_item_tenant_scope.sql` | `cef0ce5f2cafbe4fff1424f2109628e1` |
| `20261129172109` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `b03a6db0466a7e71d6530e6132979131` |
| `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `a5723b6d31b97849b5e0b8de40306738` |
| `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope.sql` | `cef0ce5f2cafbe4fff1424f2109628e1` |
| `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `b03a6db0466a7e71d6530e6132979131` |
| `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `aa25bb55650a658d3e448a7eaffe3cc1` |
| `20261129190914` | `20261130120000_crm_customer_segmentation_atomic.sql` | `cd68f97579f58ad41c2e08a5587accb0` |
| `20261129191152` | `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | `d4a8b55744492400d6e22daba4630855` |

The exact applied SQL recovered into the source files includes the existing-tenant Executive approval seed, the paid-payment-total guard in Order State Transition, and the `map_tenant_inventory_item` / `map_tenant_recipe_scope` functions in Menu & Recipe. These were missing from the earlier repository copies and are now restored from migration history, not reconstructed from the current schema.

## Historical recovery validation

The two former staging-only SQL sources are recovered byte-for-byte from historical branch `feat/executive-pos-order-workflows-20261128` and are present in the current PR branch:

- `20261129104922_20261129100000_order_management_workflows.sql`, Git blob `5de2bdcb9606ab587f774057220f9419c8f43af6`.
- `20261129104925_20261129153000_refund_request_atomic.sql`, Git blob `3bc9c0edae7dc056f0f6f85d288d0467c20e233b` (13,975 bytes; applied SQL MD5 `1490cc3145ae12da4e65c553c5487057`).

Commit `366d7a0202ba74bee554dc127fc143aef9c5d113` adds a 57-assertion pgTAP contract for Order Management; it is behavioral evidence, not the source SQL. The design draft remains explicitly excluded as a source of applied SQL. The recovery status in the matrix and source files above supersedes any earlier note that these sources were unrecovered.

## Historical disposable replay evidence

The previously successful clean disposable replay on source/test commit `08bd04756c7e138b11fb1ebc89361b94bc0ba0c3` applied all 112 repository migration files and ran all 21 pgTAP SQL test files successfully. This is historical disposable evidence, not evidence for the latest PR head.

## Latest exact-head workflow status

The last fully validated pre-recovery source/test head `a20bc9ca64208f41609deda4f5ba0cbe3a8c1a7d` had **9/9 GitHub Actions workflows PASS**, with 22 pgTAP files and 1,795 assertions. The subsequent source-recovery commits restored exact applied SQL for three alias files and corrected the Order Management source copy to match the history statement exactly. Those source changes require a fresh exact-head workflow/replay; the a20 result is not promoted as evidence for the restored head.

The restored source includes the existing-tenant Executive approval seed, the paid-payment-total guard in Order State Transition, and `map_tenant_inventory_item` / `map_tenant_recipe_scope` in Menu & Recipe. The new HQ Finance runtime test from the previous validated head remains in the current test tree and passed there for Standard and Reseller tenants, including negative tenant-Finance, self-approval and tenant/branch mismatch cases.

## Exact latest-head validation — 2026-11-30

Exact source/test head `ba4df488b8dc1be4ee03c9ca485c66306df61a1d` completed all 9 workflows successfully:
- Free quality checks: PASS.
- Disposable local Supabase migration replay: PASS; all repository migrations applied.
- pgTAP: 22 files, 1,801 assertions, PASS.
- Feature evidence acceptance and HQ manual-payment contracts: PASS.
- CRM disposable replay: PASS.
- KDS offline contract, stock transfer same-tenant boundary, procurement receiving/requisition contracts, and staging runtime CORS probes: PASS.

The HQ manual-payment runtime fixture verifies Standard and Reseller tenant approval by an HQ Finance actor without tenant membership, while tenant Finance, submitter self-approval and tenant/branch mismatch are rejected. Tender, receipt, Finance journal, audit decision and tender-total assertions pass in the disposable database.

The later runbook commit is documentation-only. Any code/test/migration changes after the exact head above require a fresh exact-head workflow run before staging consideration. No staging migration was executed.

## Staging execution planning

The gated execution plan is maintained in `docs/audits/STAGING_MIGRATION_EXECUTION_RUNBOOK_20261130.md`. It is PREPARED only; it explicitly blocks staging execution until Midtrans external evidence, payment-creation Edge retirement, backup/preflight and separate staging approval are complete.

## Read-only staging catalog comparison

The read-only catalog comparison covered the 14 unique source SQL files associated with the 17 staging history alias rows:

- **53/53** touched relations exist and have RLS enabled.
- **49/53** relations also have FORCE RLS. The four existing shared relations without FORCE RLS are `pos_sales`, `branches`, `orders`, and `kitchen_ticket_items`; their policies deny direct `anon`/`authenticated` access or restrict access to `service_role`.
- **53** policies exist across the touched relations: 47 service-role-only and 6 authenticated policies.
- **27/27** expected indexes, **5/5** explicitly added constraints and **8/8** inspected trigger definitions exist.
- Function comparison covers 57 definitions and 53 unique function names. The two historical definitions later superseded (`set_pos_sale_payment_recognition` and `pos_create_order_with_fulfillment_atomic`) match their later source migration versions; the current function bodies are accounted for by the source chain.
- ACL checks on all **53** unique functions found no EXECUTE grants to `anon` or `authenticated`. All inspected SECURITY DEFINER functions use an empty search path. Callable RPCs retain `service_role` EXECUTE; `set_pos_sale_payment_recognition` is a trigger-only function and does not require direct service-role EXECUTE.
- `dlice_dispatch_kitchen_ticket` is SECURITY INVOKER with `search_path=public`; its table references are schema-qualified. Keep this as a non-blocking hardening review item, not an alias-identity failure.

The applied SQL bytes for all 17 staging history alias rows now compare exactly with the repository source files through `supabase_migrations.schema_migrations.statements[1]`. The 17 rows map to 14 unique source files, with three duplicate/renamed history entries. There are **zero unmatched staging-only SQL versions**.

## Current disposition

- Both former staging-only SQL sources are recovered and now match the actual stored migration statements exactly.
- Exact timestamp/version matches: **94**.
- Verified content aliases: **17 staging history rows / 14 unique source files**.
- Source-only migrations not yet present in staging history: **4**:
  - `20261129133000_pos_single_cash_tender_allocation.sql`
  - `20261130121101_pos_hq_manual_payment_cross_tenant.sql`
  - `20261130121102_harden_owner_branch_assignment_json_boolean.sql`
  - `20261130121103_pos_cash_tender_single_atomic_finalize.sql`
- Unmatched staging-only SQL versions: **0**. Source/history identity is now reconciled; the four source-only migrations still require the later staging plan and explicit approval.
- **No staging migration is eligible to apply** until fresh exact-head replay passes after source recovery, the four source-only migrations are reviewed in dependency order, legacy Midtrans pending transactions have evidence-backed disposition, active HQ Finance/payment configuration prerequisites are met, and explicit staging approval is obtained.
- No remote history repair, staging write, `db push`, Edge deployment, or production action is authorized by this manifest.



## 2026-12-27 current Staging reconciliation addendum

This is a new exact Staging snapshot, separate from the historical 2026-11-30 inventory above:

- Staging source tree at SHA `d52fac495e2659e5adda4da9d3ea7b6dc5500fcf`: **182 unique migration files**.
- Supabase Staging migration history: **180 versions**.
- Source-only pending versions: `20261223160000` (Finance reseller payment lifecycle) and `20261224120000` (Delivery POD/revenue recognition).
- Remote-only versions: **0**. No applied version is missing its source file.
- The 182/180 check is read-only. No hosted migration apply or history repair has been performed.
- Backup/restore rehearsal and 150-branch concurrency passed on the same Staging SHA. P01–P15, authenticated E6 and the protected workflow reconciliation job remain SKIPPED pending trusted manual dispatch and explicit mutation authorization.
- Candidate POS PR #452 adds three additional active migrations; Domain 18 PR #306 adds one Owner branch-assignment migration. Those are candidate-branch additions and are not part of the current 182-file Staging baseline.
