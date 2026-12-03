# Supabase staging migration provenance reconciliation — 2026-12-03 (post PR #195)

## Scope and safety boundary

- Repository: `dlice8888/dlice-landing-page`
- Integration branch: `staging`
- Current staging merge commits in this batch: PR #195 `bf9ad97c9feb33007c0809a7f7f00c5a47a50ef2` (recipe BOM + cash tender forward-finalization); earlier PR #191/#194 and #179/#184 remain in history
- Supabase target: `dlice-staging` (`higoadrzxnhzbbwhdbmh`)
- Production was not queried or changed.
- No migration was bulk-applied, rewritten, deleted, or marked applied by this reconciliation.

## Current measured inventory

Counts were recalculated from the live `staging` migration directory and Supabase migration history after PR #195 merged:

| Classification | Count | Meaning |
|---|---:|---|
| Source migration files | **112** | SQL files in `supabase/migrations/` on staging |
| Applied migration rows | **116** | Rows returned by Supabase migration history |
| Exact version matches | **92** | Source timestamp exactly matches applied version |
| Canonical-name alias candidates | **19 source files / 22 applied rows** | 16 one-to-one source/history matches and 3 ambiguous source names with two applied history rows each; body equivalence not proven |
| Source-only | **1** | Source file has no exact version or canonical applied-history match |
| Database-only | **2** | Applied rows have no exact source version or canonical source match |
| Unpaired version entries | **3** | 1 source-only + 2 database-only; 22 alias-linked applied rows are mapped by canonical name, but 3 source files have duplicate applied-history candidates |

The inventory is a provenance reconciliation, not a schema-parity assertion. Supabase history exposes version/name, not an original source checksum or commit SHA. A canonical-name alias is not proof that the SQL bodies are byte-identical or semantically equivalent. Body-level review so far: 13 source/applied aliases are byte-identical, 3 are known divergent, and 3 targeted API-applied aliases still require normalized SQL/semantic review. The two PR #195 migration bodies were checked against the stored applied statements: the BOM migration is an exact body match; the preallocated-tender migration is an exact match after excluding the terminal transaction wrapper (`commit;`) and terminal whitespace omitted by the migration API. Three source files also map to two distinct applied history rows each; their individual applied-row provenance remains ambiguous and is not counted as additional source migrations.

## Canonical-name alias candidates

| Source file | Applied version | Applied history name |
|---|---|---|
| `20261128101500_executive_sales_monitor.sql` | `20261129104905` | `20261128101500_executive_sales_monitor` |
| `20261128102000_executive_approval_center.sql` | `20261129104739` | `20261128102000_executive_approval_center` |
| `20261128103000_pos_shift_cash_workflow.sql` | `20261129104908` | `20261128103000_pos_shift_cash_workflow` |
| `20261128103500_order_state_transition_atomic.sql` | `20261129104911` | `20261128103500_order_state_transition_atomic` |
| `20261128104000_pos_sale_fulfillment_types.sql` | `20261129104914` | `20261128104000_pos_sale_fulfillment_types` |
| `20261129050000_menu_recipe_workflows.sql` | `20261129104916` | `20261129050000_menu_recipe_workflows` |
| `20261129051000_kitchen_production_workflows.sql` | `20261129104919` | `20261129051000_kitchen_production_workflows` |
| `20261129153600_pos_manual_approval_atomic_tender_finalize.sql` | `20261129163650` | `pos_manual_approval_atomic_tender_finalize` |
| `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `20261129171431` | `pos_cash_tender_receipt_finance_finalization` (ambiguous duplicate) |
| `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization` |
| `20261130102500_kds_ticket_item_tenant_scope.sql` | `20261129171529` | `kds_ticket_item_tenant_scope` (ambiguous duplicate) |
| `20261130102500_kds_ticket_item_tenant_scope.sql` | `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope` |
| `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `20261129172109` | `admin_profile_audited_security_definer_owner_guard` (ambiguous duplicate) |
| `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard` |
| `20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer` |
| `20261130120000_crm_customer_segmentation_atomic.sql` | `20261129190914` | `crm_customer_segmentation_atomic` |
| `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | `20261129191152` | `pos_midtrans_snap_v4_redirect_allowlist` |
| `20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql` | `20261203130840` | `pos_cash_reconciliation_idempotency_close_gate` |
| `20261203130000_pos_sale_tenant_recipe_bom_consumption.sql` | `20261203140622` | `pos_sale_tenant_recipe_bom_consumption` |
| `20261203134000_pos_cash_preallocated_tender_finalization.sql` | `20261203140629` | `pos_cash_preallocated_tender_finalization` |
| `20261203123000_pos_cash_tender_allocation_forward_fix.sql` | `20261203130700` | `pos_cash_tender_allocation_forward_fix` |
| `20261203140000_tenant_cashier_membership_access_atomic.sql` | `20261203130729` | `tenant_cashier_membership_access_atomic` |

These 19 source files link to 22 applied history rows by canonical name. Thirteen source/applied bodies are byte-identical; three earlier pairs have divergent applied bodies; three targeted API-applied aliases remain body-unresolved. The two PR #195 aliases now have direct body-level confirmation against stored applied statements (with the migration API's transaction-wrapper normalization noted above). Three source names also have duplicate applied-history rows and require row-level provenance recovery. Do not insert source timestamps into migration history or rename files to force a numerical match.

## Body-equivalence review status

- Byte-identical: 13 source/applied alias bodies, including the two PR #195 migrations after applying the exact migration-API transaction-wrapper normalization described below.
- Known divergent: 3 alias pairs (`20261128102000_executive_approval_center`, `20261128103500_order_state_transition_atomic`, `20261129050000_menu_recipe_workflows`); retain the recovered applied SQL and do not replace it with the current source file.
- Unresolved: 3 targeted API-applied migrations (`20261203120000_pos_cash_reconciliation_idempotency_close_gate`, `20261203123000_pos_cash_tender_allocation_forward_fix`, `20261203140000_tenant_cashier_membership_access_atomic`). Compare normalized SQL and live function/schema effects before claiming equivalence.
- PR #195 body checks: `20261203130000_pos_sale_tenant_recipe_bom_consumption.sql` exactly matches the applied statement (SHA-256 `29feb2bdbfb42cd459c6a8d3e8c8188cf1563746b6cc59eda59a8522504bb815`). `20261203134000_pos_cash_preallocated_tender_finalization.sql` matches the stored statement after removing the terminal `commit;` and terminal whitespace omitted by the migration API (normalized SHA-256 `a8d8479dca36b82aa9e3410c8e5f6b033de5dd60224f95433265c6873146e065`).
- Duplicate history candidates: three source files (`pos_cash_tender_receipt_finance_finalization`, `kds_ticket_item_tenant_scope`, `admin_profile_audited_security_definer_owner_guard`) each have two applied history rows with the same canonical name. Both rows in each pair have identical stored statement SHA-256 values: `a5723b6d31b97849b5e0b8de40306738` (cash tender/receipt/Finance), `cef0ce5f2cafbe4fff1424f2109628e1` (KDS tenant scope), and `b03a6db0466a7e71d6530e6132979131` (admin profile owner guard). This proves duplicate body identity for each pair, but not which source commit originally applied each row; retain the row-level provenance ambiguity and do not choose one by timestamp alone.

## Source-only migration

- `20261129133000_pos_single_cash_tender_allocation.sql` — older full-function replacement intentionally not applied. Its required cash-tender allocation behavior is provided by the narrow forward-fix migration already recorded in staging. Do not apply the old full replacement over the current POS RPC.

## Database-only applied history

| Applied version | Applied history name |
|---|---|
| `20261129104922` | `20261129100000_order_management_workflows` |
| `20261129104925` | `20261129153000_refund_request_atomic` |

The SQL provenance for these two applied rows is not present as a matching canonical migration file in the current staging source tree. Recover archived SQL and original commit provenance before asserting source parity or attempting any repair.

## Targeted migrations applied earlier to staging

These five targeted migrations were applied individually through the Supabase migration API; they are included in the 116 applied rows above:

1. `pos_cash_tender_allocation_forward_fix` — applied version `20261203130700`.
2. `tenant_cashier_membership_access_atomic` — applied version `20261203130729`.
3. `pos_cash_reconciliation_idempotency_close_gate` — applied version `20261203130840`.
4. `pos_sale_tenant_recipe_bom_consumption` — applied version `20261203140622`.
5. `pos_cash_preallocated_tender_finalization` — applied version `20261203140629`.

Post-apply checks previously confirmed the cash tender write path, cashier access RPC, cash reconciliation RPC, shift-close RPC, immutable snapshot trigger, unique shift snapshot index, and service-role-only ACLs. At the time of the last SQL check, reconciliation snapshots and cash movements were still zero; therefore those schema/RPC checks do not establish POS E6 runtime completion.

## Next reconciliation steps

1. Complete normalized body and live-definition review for the three unresolved targeted API-applied aliases; retain the three divergent aliases as historical divergence and the three duplicate-row pairs as same-body but row-provenance ambiguous.
2. Recover the two database-only SQL sources and commit provenance.
3. Keep the single source-only full POS function replacement unapplied unless a reviewed, targeted forward migration is demonstrably insufficient.
4. PR #195 is merged. Its two targeted migrations are present in staging history; verify their live effects and finish authenticated Cashier POS E6 before claiming cash-drawer completion.
5. After any future targeted migration, recalculate source/applied inventories and rerun disposable migration replay.

## Release and production boundary

- No production database, secret, environment, deployment, or data was changed.
- `TENANT_ISOLATION_RELEASED=false` remains unchanged.
- `PUBLIC_TENANT_ROUTING_RELEASED=false` remains unchanged.
- No bulk migration apply was performed.
