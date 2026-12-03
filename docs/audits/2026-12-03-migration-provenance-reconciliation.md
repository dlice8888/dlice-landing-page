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

The eight name/suffix matches were compared at SQL-body level against the stored applied statement arrays:
- Five pairs are byte-identical between the source file and applied body.
- Three pairs differ; their exact applied bodies are preserved in `recovered-applied-migration-sql-2026-12-03.md`.
The 30 database-only records also have their exact applied SQL bodies preserved in that non-executable archive. No migration history row was modified.

| Source file version/name | Applied version | Content result |
|---|---:|---|
| `20261128101500_executive_sales_monitor` | `20261129104905` | Exact match |
| `20261128102000_executive_approval_center` | `20261129104739` | Divergent applied body archived |
| `20261128103000_pos_shift_cash_workflow` | `20261129104908` | Exact match |
| `20261128103500_order_state_transition_atomic` | `20261129104911` | Divergent applied body archived |
| `20261128104000_pos_sale_fulfillment_types` | `20261129104914` | Exact match |
| `20261129050000_menu_recipe_workflows` | `20261129104916` | Divergent applied body archived |
| `20261129051000_kitchen_production_workflows` | `20261129104919` | Exact match |
| `20261130120000_crm_customer_segmentation_atomic` | `20261129190914` | Exact match |

Even the five byte-identical pairs remain version-mismatched from the migration CLI's perspective. Do not run `supabase db push` or bulk migration apply until the version aliases and all unmatched records receive an approved disposition.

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


## Applied SQL body recovery and object-level attribution

The migration history table `supabase_migrations.schema_migrations` contains `statements` and `rollback` arrays in addition to version/name. Read-only inspection recovered the SQL body for every one of the 30 applied-only records listed above. Each record has 1 statement(s); SQL bytes and MD5 below are computed from `array_to_string(statements, E'\\n;\\n')`. The recovered SQL bodies are preserved for provenance in `docs/audits/recovered-applied-migration-sql-2026-12-03.md`, outside `supabase/migrations/`. This archive is explicitly non-executable and is not a replacement migration.

| Applied version | Recorded name | Statements | SQL bytes | SQL MD5 | DDL/object attribution |
|---|---|---:|---:|---|---|
| `20261129104922` | `20261129100000_order_management_workflows` | 1 | 75201 | `b34d607c6a18f6295d11bf20386814e3` | fn:public.create_order_with_reservations<br>fn:public.list_unified_order_queue<br>fn:public.generate_business_order_number<br>fn:public.append_order_timeline_event<br>fn:public.list_order_timeline<br>fn:public.get_customer_order_history_by_token<br>fn:public.cancel_order_with_compensations<br>fn:public.materialize_order_cancellation_refund<br>fn:public.sync_order_cancellation_refund_from_ledger<br>fn:public.claim_order_notification_outbox<br>fn:public.complete_order_notification_attempt<br>fn:public.record_order_notification_failure<br>fn:public.quote_order_availability<br>fn:public.reserve_order_branch<br>fn:public.release_order_branch_capacity<br>table:public.branch_operating_hours<br>table:public.branch_operating_exceptions<br>table:public.branch_service_areas<br>table:public.branch_capacity_slots<br>table:public.order_branch_routing_decisions<br>table:public.order_timeline_events<br>table:public.order_cancellation_requests<br>table:public.order_refund_requests<br>table:public.order_notification_preferences<br>table:public.order_notification_outbox<br>table:public.order_notification_attempts<br>table:public.order_business_number_sequences<br>alter:public.orders add column if not exists business_order_number text<br>alter:public.orders add column if not exists version integer not null default 1<br>alter:public.branches add column if not exists business_day_cutoff time not null default time<br>alter:public.orders drop constraint if exists orders_payment_status_check<br>alter:public.orders add constraint orders_payment_status_check<br>alter:public.order_status_history drop constraint if exists order_status_history_status_type_check<br>alter:public.order_status_history add constraint order_status_history_status_type_check<br>alter:public.<br>alter:public.order_branch_routing_decisions<br>idx:orders_business_order_number_key@public.orders<br>idx:branch_service_areas_postal_idx@public.branch_service_areas using gin<br>idx:order_timeline_events_order_idx@public.order_timeline_events<br>idx:order_notification_outbox_claim_idx@public.order_notification_outbox<br>trg:trg_sync_order_cancellation_refund_from_ledger@public.refund_records<br>policy:service_role_only@public. |
| `20261129104925` | `20261129153000_refund_request_atomic` | 1 | 13975 | `1490cc3145ae12da4e65c553c5487057` | fn:public.erp_guard_refund_amount<br>fn:public.erp_create_refund_request_atomic<br>alter:public.pos_sales drop constraint if exists pos_sales_payment_status_check<br>alter:public.pos_sales add constraint pos_sales_payment_status_check<br>alter:public.refund_records<br>idx:refund_records_request_idempotency_idx@public.refund_records |
| `20261129144343` | `tenant_account_type_hq_authority` | 1 | 6415 | `d7b16c2eb70df19319841db5fc33b74c` | fn:public.prevent_tenant_account_type_event_mutation<br>fn:public.set_tenant_account_type_atomic<br>table:public.tenant_account_type_events<br>alter:public.tenants<br>alter:public.tenants validate constraint tenants_account_type_check<br>alter:public.tenant_account_type_events enable row level security<br>idx:tenant_account_type_events_tenant_created_idx@public.tenant_account_type_events<br>trg:tenant_account_type_events_immutable@public.tenant_account_type_events<br>policy:tenant_account_type_events_deny_direct_client_access@public.tenant_account_type_events for all to anon |
| `20261129144700` | `tenant_account_type_actor_fk_index` | 1 | 142 | `223c23ccb7e1b1906cc00bdde5db46a4` | idx:tenant_account_type_events_actor_created_idx@public.tenant_account_type_events |
| `20261129145201` | `pos_payment_intent_midtrans_event_atomic` | 1 | 18588 | `c441554a6bf5c31d069f9a886635528e` | fn:public.enforce_pos_tenant_payment_policy<br>fn:public.pos_create_payment_intent_atomic<br>fn:public.pos_apply_provider_event_atomic<br>table:public.pos_payment_intents<br>table:public.pos_provider_events<br>alter:public.pos_sales drop constraint if exists pos_sales_payment_method_check<br>alter:public.pos_sales add constraint pos_sales_payment_method_check<br>alter:public.pos_sale_tenders drop constraint if exists pos_sale_tenders_payment_method_check<br>alter:public.pos_sale_tenders add constraint pos_sale_tenders_payment_method_check<br>alter:public.pos_payment_intents enable row level security<br>alter:public.pos_provider_events enable row level security<br>idx:pos_payment_intents_tenant_status_created_idx@public.pos_payment_intents<br>idx:pos_payment_intents_branch_created_idx@public.pos_payment_intents<br>idx:pos_provider_events_tenant_sale_idx@public.pos_provider_events<br>idx:pos_provider_events_intent_idx@public.pos_provider_events<br>idx:finance_journal_pos_payment_source_uidx@public.finance_journal_entries<br>trg:a_pos_sales_tenant_payment_policy@public.pos_sales<br>policy:pos_payment_intents_deny_direct_client_access@public.pos_payment_intents<br>policy:pos_provider_events_deny_direct_client_access@public.pos_provider_events |
| `20261129145243` | `pos_midtrans_event_guard_and_receipt_snapshot_fix` | 1 | 2834 | `ad30036dc00d576d583d741d6fecd88f` | idx:pos_payment_intents_created_by_idx@public.pos_payment_intents<br>idx:pos_provider_events_branch_received_idx@public.pos_provider_events |
| `20261129145439` | `pos_reseller_manual_approval_and_tender_atomic` | 1 | 19484 | `a1eb814552a6f4f5159e11dd04bf9cf7` | fn:public.prevent_pos_manual_payment_ledger_mutation<br>fn:public.pos_submit_manual_payment_atomic<br>fn:public.pos_decide_manual_payment_atomic<br>fn:public.pos_record_tender_atomic<br>table:public.pos_manual_payment_submissions<br>table:public.pos_manual_payment_decisions<br>table:public.pos_tender_idempotency_requests<br>alter:public.pos_manual_payment_submissions enable row level security<br>alter:public.pos_manual_payment_decisions enable row level security<br>alter:public.pos_tender_idempotency_requests enable row level security<br>idx:pos_manual_payment_submissions_sale_idx@public.pos_manual_payment_submissions<br>idx:pos_manual_payment_submissions_submitted_by_idx@public.pos_manual_payment_submissions<br>idx:pos_manual_payment_decisions_tenant_created_idx@public.pos_manual_payment_decisions<br>idx:pos_manual_payment_decisions_approver_idx@public.pos_manual_payment_decisions<br>idx:pos_tender_idempotency_sale_idx@public.pos_tender_idempotency_requests<br>trg:pos_manual_payment_submissions_immutable@public.pos_manual_payment_submissions<br>trg:pos_manual_payment_decisions_immutable@public.pos_manual_payment_decisions<br>policy:pos_manual_payment_submissions_deny_direct_client_access@public.pos_manual_payment_submissions<br>policy:pos_manual_payment_decisions_deny_direct_client_access@public.pos_manual_payment_decisions<br>policy:pos_tender_idempotency_requests_deny_direct_client_access@public.pos_tender_idempotency_requests |
| `20261129145823` | `pos_midtrans_duplicate_success_guard` | 1 | 2037 | `2d20b6a46faa2a6dca60323ff015c159` | No DDL object pattern detected |
| `20261129150019` | `pos_payment_ledger_fk_indexes` | 1 | 551 | `bb649c252dc11efc0375e84db1a0a4d3` | idx:pos_provider_events_sale_received_idx@public.pos_provider_events<br>idx:pos_manual_payment_submissions_branch_created_idx@public.pos_manual_payment_submissions<br>idx:pos_manual_payment_submissions_sale_created_idx@public.pos_manual_payment_submissions<br>idx:pos_manual_payment_decisions_branch_created_idx@public.pos_manual_payment_decisions |
| `20261129150426` | `pos_manual_proof_object_validation` | 1 | 1321 | `523eb27a8667cb79e26446ee02449887` | No DDL object pattern detected |
| `20261129150921` | `pos_midtrans_settlement_finance_reconciliation` | 1 | 6698 | `d5f04978f637d88bf0a752f977b312dc` | fn:public.pos_reconcile_settlement_atomic<br>alter:public.payment_settlements<br>alter:public.payment_settlements drop constraint if exists payment_settlements_payment_method_check<br>alter:public.payment_settlements add constraint payment_settlements_payment_method_check<br>idx:payment_settlements_tenant_created_idx@public.payment_settlements<br>idx:finance_journal_pos_settlement_source_uidx@public.finance_journal_entries |
| `20261129151238` | `pos_refund_void_compensation_atomic` | 1 | 25098 | `1019383ec39ebd9d5d57f53148acaa46` | fn:public.set_pos_sale_payment_recognition<br>fn:public.pos_request_refund_atomic<br>fn:public.pos_decide_refund_atomic<br>fn:public.pos_process_refund_atomic<br>fn:public.pos_void_sale_atomic<br>table:public.pos_refund_items<br>table:public.pos_refund_process_requests<br>table:public.pos_sale_void_requests<br>alter:public.refund_records<br>alter:public.pos_refund_items enable row level security<br>alter:public.pos_refund_process_requests enable row level security<br>alter:public.pos_sale_void_requests enable row level security<br>idx:refund_records_tenant_branch_created_idx@public.refund_records<br>idx:refund_records_tenant_idempotency_uidx@public.refund_records<br>idx:finance_journal_pos_refund_source_uidx@public.finance_journal_entries<br>idx:pos_refund_items_tenant_sale_item_idx@public.pos_refund_items<br>idx:pos_refund_items_branch_created_idx@public.pos_refund_items<br>idx:pos_refund_process_requests_refund_idx@public.pos_refund_process_requests<br>idx:pos_sale_void_requests_branch_created_idx@public.pos_sale_void_requests<br>policy:pos_refund_items_deny_direct_client_access@public.pos_refund_items for all to anon<br>policy:pos_refund_process_requests_deny_direct_client_access@public.pos_refund_process_requests for all to anon<br>policy:pos_sale_void_requests_deny_direct_client_access@public.pos_sale_void_requests for all to anon |
| `20261129151338` | `pos_refund_ledger_immutability_and_limits` | 1 | 4736 | `3970cc1fdb71eb70bb240b304857a72f` | trg:pos_refund_items_immutable@public.pos_refund_items<br>trg:pos_refund_process_requests_immutable@public.pos_refund_process_requests<br>trg:pos_sale_void_requests_immutable@public.pos_sale_void_requests |
| `20261129151410` | `pos_payment_success_dispatch_kds` | 1 | 349 | `3ce1309d3460a366b550207034e4ae22` | trg:pos_sales_payment_success_kds_dispatch@public.pos_sales |
| `20261129151614` | `pos_refund_requires_verified_tender` | 1 | 1120 | `86cce747b9fd5a2f2b49fac2ce6ef4d3` | No DDL object pattern detected |
| `20261129152426` | `pos_midtrans_snap_transaction_persistence` | 1 | 2857 | `eb4da1a7748af61d6e89ee0dece6bda7` | fn:public.pos_attach_midtrans_snap_atomic<br>alter:public.pos_payment_intents |
| `20261129152910` | `pos_refund_approval_version_and_claim_context` | 1 | 3862 | `f7d6be55752957c689d39e296c1de652` | No DDL object pattern detected |
| `20261129153253` | `pos_reseller_hq_payment_instructions` | 1 | 9648 | `c8c9e897c8791109b35883fd4dab997e` | fn:public.pos_set_reseller_payment_instructions_atomic<br>fn:public.pos_get_reseller_payment_instructions_atomic<br>fn:public.pos_get_reseller_bank_account_number_atomic<br>table:public.reseller_payment_instructions<br>alter:public.reseller_payment_instructions enable row level security<br>idx:reseller_payment_instructions_tenant_effective_idx@public.reseller_payment_instructions<br>idx:reseller_payment_instructions_creator_idx@public.reseller_payment_instructions<br>trg:reseller_payment_instructions_immutable@public.reseller_payment_instructions<br>policy:reseller_payment_instructions_deny_direct_client_access@public.reseller_payment_instructions |
| `20261129153402` | `pos_reseller_payment_instruction_vault_publish` | 1 | 2097 | `0394e31d1c8eaaff5eaf7e6c2a249e15` | fn:public.pos_publish_reseller_payment_instructions_atomic |
| `20261129163650` | `pos_manual_approval_atomic_tender_finalize` | 1 | 4083 | `4ebb0615f45b29ebf1b8a2d850b2dd06` | fn:public.pos_decide_manual_payment_atomic |
| `20261129165134` | `pos_unified_manual_midtrans_settlement_reconciliation` | 1 | 8549 | `7955faa55ded9fd05a417588e412cfb2` | fn:public.pos_reconcile_settlement_atomic |
| `20261129165214` | `pos_settlement_actor_authorization_null_guard` | 1 | 8562 | `5460b7cd3a31aedb7d3234aa945b39be` | fn:public.pos_reconcile_settlement_atomic |
| `20261129171431` | `pos_cash_tender_receipt_finance_finalization` | 1 | 7646 | `a5723b6d31b97849b5e0b8de40306738` | fn:public.pos_create_order_with_fulfillment_atomic |
| `20261129171529` | `kds_ticket_item_tenant_scope` | 1 | 2201 | `cef0ce5f2cafbe4fff1424f2109628e1` | fn:public.dlice_dispatch_kitchen_ticket |
| `20261129172109` | `admin_profile_audited_security_definer_owner_guard` | 1 | 3745 | `b03a6db0466a7e71d6530e6132979131` | fn:public.dlice_create_admin_profile_audited |
| `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization` | 1 | 7646 | `a5723b6d31b97849b5e0b8de40306738` | fn:public.pos_create_order_with_fulfillment_atomic |
| `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope` | 1 | 2201 | `cef0ce5f2cafbe4fff1424f2109628e1` | fn:public.dlice_dispatch_kitchen_ticket |
| `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard` | 1 | 3745 | `b03a6db0466a7e71d6530e6132979131` | fn:public.dlice_create_admin_profile_audited |
| `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer` | 1 | 1297 | `aa25bb55650a658d3e448a7eaffe3cc1` | No DDL object pattern detected |
| `20261129191152` | `pos_midtrans_snap_v4_redirect_allowlist` | 1 | 2707 | `d4a8b55744492400d6e22daba4630855` | fn:public.pos_attach_midtrans_snap_atomic |

### Duplicate SQL bodies in applied history

Three pairs of applied records have byte-identical statement-array MD5 values. These are duplicate history records, not three additional unique SQL changes:
- `a5723b6d31b97849b5e0b8de40306738`: `20261129171431` (`pos_cash_tender_receipt_finance_finalization`) = `20261129172425` (`20261130102000_pos_cash_tender_receipt_finance_finalization`)
- `cef0ce5f2cafbe4fff1424f2109628e1`: `20261129171529` (`kds_ticket_item_tenant_scope`) = `20261129172429` (`20261130102500_kds_ticket_item_tenant_scope`)
- `b03a6db0466a7e71d6530e6132979131`: `20261129172109` (`admin_profile_audited_security_definer_owner_guard`) = `20261129172431` (`20261130103000_admin_profile_audited_security_definer_owner_guard`)

Thus the 30 database-only version records represent 27 distinct SQL bodies after identical pairs are collapsed. Keep both history records visible in the inventory; do not delete or rewrite them. The duplicate entries require explicit disposition in the migration provenance register.

### Cash-tender source-only confirmation

The one unmatched source file is `20261129133000_pos_single_cash_tender_allocation.sql`. Its intended SQL adds a cash tender insert to `erp_create_pos_sale_idempotent`. The live staging function definition has no such insert, and no `pos_sales` trigger inserts tender rows. The applied-only recovered SQL bodies do not replace this missing sale-path write: the applied tender inserts belong to provider-event/manual-tender RPCs, not the POS sale idempotent RPC. This confirms the forward-fix migration in PR #188 is a targeted functional repair, not a replay of the older source migration.

## Confirmed schema parity gap: tenant account classification

Read-only staging catalog inspection and the disposable replay produced a concrete example of why filename reconciliation alone is insufficient:

- Staging has `public.tenants.account_type` with default `standard`, plus constraint `tenants_account_type_check`.
- The applied SQL body that adds it is migration `20261129144343_tenant_account_type_hq_authority`; the next applied-only migration `20261129144700_tenant_account_type_actor_fk_index` adds the actor/created index for `tenant_account_type_events`.
- These migration records are among the applied-only SQL recovered in the archival file, but neither is in the current 82-file executable source directory.
- The canonical disposable replay therefore does not have `tenants.account_type`. The first concurrency-harness attempt failed at fixture setup with `column "account_type" of relation "tenants" does not exist`; the harness was corrected to use the canonical source schema, not to add a guessed column.
- Applied staging functions such as `pos_create_order_with_fulfillment_atomic` and `pos_reconcile_settlement_atomic` read `tenants.account_type`, so this is a genuine staging-vs-disposable schema parity gap with runtime impact.

Disposition: keep the exact recovered migration SQL in the non-executable archive until the project decides whether to restore original migration sources (same version/name and verified ordering) or provide another approved source-of-truth path. Do not create a replacement migration, rewrite applied history, or bulk-apply anything.

## Targeted source restoration after the read-only audit

PR #190 restores the exact applied migration body `20261129171529_kds_ticket_item_tenant_scope` as `supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql`. This applied record updates `dlice_dispatch_kitchen_ticket()` to populate the required `tenant_id` and `branch_id` on KDS ticket items. The restoration is source-only; it does not reapply or mutate staging. It reduces the version-only database-only count by one on the PR #190 branch (from 38 to 37), while the duplicate applied version `20261129172429` remains an unmatched duplicate and is not duplicated in source. The staging baseline inventory in this report remains 82 source files / 111 applied records as captured before that PR.

## Updated disposition

- The exact applied SQL for all 30 database-only records and the 3 divergent alias bodies is preserved in the non-executable archive; the remaining work is commit/source provenance and object-level schema attribution.
- The eight alias pairs are content-classified: five exact, three divergent.
- Three identical SQL pairs among the 30 database-only records remain flagged as duplicate history entries.
- The one source-only POS cash tender migration is not in applied history; the live POS sale RPC lacks its tender insert, so PR #188 carries a targeted forward patch rather than applying that older source file.
- No migration history was edited; no staging migration was applied by this audit; production remains untouched.

## Reconciliation procedure still required

1. Recover source SQL or immutable commit provenance for the 30 applied-only records.
2. Compare recovered SQL with the current catalog: tables, columns, constraints, indexes, triggers, policies, grants, functions, and function ACL/security mode.
3. The eight name/suffix-equivalent pairs have been byte-compared: five exact, three divergent; the three divergent applied bodies are archived. Decide the approved version-alias disposition without rewriting history.
4. The one unmatched source file, `20261129133000_pos_single_cash_tender_allocation.sql`, is confirmed not applied and has no same-function applied body; do not apply it. Its required cash tender behavior is handled by the narrow forward fix in PR #188.
5. Produce an object-level disposition for every applied-only migration before any further targeted migration.
6. Keep staging migration replay, authenticated E2E, and explicit approval as release gates.

## Disposition

- No bulk apply.
- No migration replacement or history rewrite.
- No changes to production.
- No merge or release approval implied by this report.
- Migration provenance status remains **PARTIAL / BLOCKED pending SQL provenance and object-level schema diff**.
