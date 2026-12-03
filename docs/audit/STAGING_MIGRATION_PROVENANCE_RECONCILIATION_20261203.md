# Supabase staging migration provenance reconciliation — 2026-12-03 (post PR #179/#184)

## Scope and safety boundary

- Repository: `dlice8888/dlice-landing-page`
- Integration branch: `staging`
- Current staging merge commits in this batch: PR #184 `59c3113810b2ed8a6617992ceb9f5979aeae36ce`; PR #179 `8694b186d753357613843eb5e78ab4e8152a1d99`
- Supabase target: `dlice-staging` (`higoadrzxnhzbbwhdbmh`)
- Production was not queried or changed.
- No migration was bulk-applied, rewritten, deleted, or marked applied by this reconciliation.

## Current measured inventory

Counts were recalculated from the live `staging` migration directory and Supabase migration history after PR #179 merged:

| Classification | Count | Meaning |
|---|---:|---|
| Source migration files | **110** | SQL files in `supabase/migrations/` on staging |
| Applied migration rows | **114** | Rows returned by Supabase migration history |
| Exact version matches | **92** | Source timestamp exactly matches applied version |
| Canonical-name alias candidates | **17 pairs** | Same canonical name, different source/applied version; body equivalence not proven |
| Source-only | **1** | Source file has no exact version or canonical applied-history match |
| Database-only | **2** | Applied rows have no exact source version or canonical source match |
| Unpaired version entries | **37** | 17 alias pairs × 2 + 1 source-only + 2 database-only |

The inventory is a provenance reconciliation, not a schema-parity assertion. Supabase history exposes version/name, not an original source checksum or commit SHA. A canonical-name alias is not proof that the SQL bodies are byte-identical or semantically equivalent. Body-level review so far: 6 source files restored by PR #179 are byte-for-byte identical to their archived applied statements; the earlier 8 alias comparison found 5 byte-identical pairs and 3 divergent pairs; the 3 API-applied aliases created on 2026-12-03 have different direct MD5 fingerprints from their source files and require normalized SQL/semantic review. Thus 11 pairs are byte-identical, 3 are known divergent, and 3 remain body-unresolved.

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
| `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization` |
| `20261130102500_kds_ticket_item_tenant_scope.sql` | `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope` |
| `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard` |
| `20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer` |
| `20261130120000_crm_customer_segmentation_atomic.sql` | `20261129190914` | `crm_customer_segmentation_atomic` |
| `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | `20261129191152` | `pos_midtrans_snap_v4_redirect_allowlist` |
| `20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql` | `20261203130840` | `pos_cash_reconciliation_idempotency_close_gate` |
| `20261203123000_pos_cash_tender_allocation_forward_fix.sql` | `20261203130700` | `pos_cash_tender_allocation_forward_fix` |
| `20261203140000_tenant_cashier_membership_access_atomic.sql` | `20261203130729` | `tenant_cashier_membership_access_atomic` |

These 17 pairs remain version aliases, not interchangeable migrations. Six restored source/applied bodies are byte-identical; five earlier pairs were also byte-identical; three earlier pairs have divergent applied bodies; and three API-applied pairs have differing direct body fingerprints pending normalized semantic review. Do not insert source timestamps into migration history or rename files to force a numerical match.

## Body-equivalence review status\n\n- Byte-identical: 11 alias pairs (6 verified against the recovered archive after PR #179; 5 from the earlier eight-pair comparison).\n- Known divergent: 3 alias pairs (`20261128102000_executive_approval_center`, `20261128103500_order_state_transition_atomic`, `20261129050000_menu_recipe_workflows`); retain the recovered applied SQL and do not replace it with the current source file.\n- Unresolved: 3 API-applied aliases (`20261203120000_pos_cash_reconciliation_idempotency_close_gate`, `20261203123000_pos_cash_tender_allocation_forward_fix`, `20261203140000_tenant_cashier_membership_access_atomic`) have direct MD5 mismatches against their current source file text. The API statement-array representation may differ; perform normalized SQL comparison and live function/schema review before claiming equivalence.\n\n## Source-only migration

- `20261129133000_pos_single_cash_tender_allocation.sql` — older full-function replacement intentionally not applied. Its required cash-tender allocation behavior is provided by the narrow forward-fix migration already recorded in staging. Do not apply the old full replacement over the current POS RPC.

## Database-only applied history

| Applied version | Applied history name |
|---|---|
| `20261129104922` | `20261129100000_order_management_workflows` |
| `20261129104925` | `20261129153000_refund_request_atomic` |

The SQL provenance for these two applied rows is not present as a matching canonical migration file in the current staging source tree. Recover archived SQL and original commit provenance before asserting source parity or attempting any repair.

## Targeted migrations applied earlier to staging

These three targeted migrations were applied individually through the Supabase migration API; they are included in the 114 applied rows above:

1. `pos_cash_tender_allocation_forward_fix` — applied version `20261203130700`.
2. `tenant_cashier_membership_access_atomic` — applied version `20261203130729`.
3. `pos_cash_reconciliation_idempotency_close_gate` — applied version `20261203130840`.

Post-apply checks previously confirmed the cash tender write path, cashier access RPC, cash reconciliation RPC, shift-close RPC, immutable snapshot trigger, unique shift snapshot index, and service-role-only ACLs. At the time of the last SQL check, reconciliation snapshots and cash movements were still zero; therefore those schema/RPC checks do not establish POS E6 runtime completion.

## Next reconciliation steps

1. Compare the SQL bodies of all 17 alias candidates against recovered applied SQL, then compare live schema/function definitions; do not infer equivalence from names.
2. Recover the two database-only SQL sources and commit provenance.
3. Keep the single source-only full POS function replacement unapplied unless a reviewed, targeted forward migration is demonstrably insufficient.
4. For PR #190, separate the new recipe-BOM consumption migration from migrations already applied through other version aliases; apply only the unique reviewed BOM migration after its Edge Function and tests are integrated.
5. After any future targeted migration, recalculate source/applied inventories and rerun disposable migration replay.

## Release and production boundary

- No production database, secret, environment, deployment, or data was changed.
- `TENANT_ISOLATION_RELEASED=false` remains unchanged.
- `PUBLIC_TENANT_ROUTING_RELEASED=false` remains unchanged.
- No bulk migration apply was performed.
