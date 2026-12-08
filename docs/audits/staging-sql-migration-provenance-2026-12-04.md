# Staging SQL migration provenance — 2026-12-04

Scope: Supabase staging project `higoadrzxnhzbbwhdbmh`, Git ref `staging`, inspected against commit `96e6c50f74f8d362043bb2068f75f1460a500409`.

## Reconciled counts

- Applied records in `supabase_migrations.schema_migrations`: **118**
- SQL files under `supabase/migrations` in the inspected staging tree: **114**
- Source files with byte-identical raw-body MD5 to at least one applied record: **65**
- Source files with matching comment/whitespace-normalized SQL token stream against a same-name/alias applied candidate: **95**
- Applied records covered by those 95 source files: **98** (three source files map to two identical applied records each)
- Same-name/alias candidates whose normalized bodies still differ: **18**
- Applied-only records: **2** (both recovered bodies were compared to the archival SQL and normalized-match)
- Source-only files: **1**
- Applied-ledger provenance inventory: **COMPLETE** — all 118 applied bodies are mapped to a normalized source match, a preserved divergent body, or a recovered applied-only archive. Source/applied body parity remains **PARTIAL** because 18 divergences still require source-history adjudication; no automatic rewrite or replay is safe.

No pre-existing migration was deleted, renamed, marked applied, or replayed. One additive forward migration was applied explicitly to staging; its Supabase-assigned version is `20261204151154`, and its source body matches the applied body byte-for-byte.

## Exact duplicate applied bodies

The following pairs have identical stored SQL-body MD5 values (computed from the stored `statements` array joined with LF):

| Applied version | Applied name | Stored body MD5 |
|---|---|---|
| `20261129171431` | `pos_cash_tender_receipt_finance_finalization` | `a5723b6d31b97849b5e0b8de40306738` |
| `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization` | `a5723b6d31b97849b5e0b8de40306738` |

| Applied version | Applied name | Stored body MD5 |
|---|---|---|
| `20261129172109` | `admin_profile_audited_security_definer_owner_guard` | `b03a6db0466a7e71d6530e6132979131` |
| `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard` | `b03a6db0466a7e71d6530e6132979131` |

| Applied version | Applied name | Stored body MD5 |
|---|---|---|
| `20261129171529` | `kds_ticket_item_tenant_scope` | `cef0ce5f2cafbe4fff1424f2109628e1` |
| `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope` | `cef0ce5f2cafbe4fff1424f2109628e1` |

These are duplicate applied bodies, not authorization to delete migration history. Preserve both records until the original deployment history and all dependent environments have been reconciled.

## Normalized body comparison

For each source file, the current inspection compared its complete raw SQL body with the applied `statements[1]` body for same-name or filename-alias candidates. The normalization:
- preserves single-quoted strings and double-quoted identifiers;
- preserves dollar-quoted function bodies while normalizing code whitespace inside them;
- removes SQL line/block comments;
- collapses code whitespace and removes formatting whitespace around `(),;[]`.

Results: **95/114** source files matched an applied candidate after this normalization; **65/114** also matched byte-for-byte by raw MD5. A legacy stored body with escaped line-feed separators was normalized as whitespace only outside quoted literals. The three identical applied-body pairs are each matched by their corresponding single source file, giving 98 matched applied rows. The newly applied historical tender repair migration is byte-identical to its source after aligning the source filename to the version assigned by Supabase (`20261204151154`).

The following 18 same-name/alias candidates did not match after normalization. Their exact applied SQL bodies are preserved in `docs/audits/applied-migration-divergent-bodies-2026-12-04.md`. Treat these as body divergences requiring source-history review, not as permission to replay either version:

| Source file | Applied version | Applied name |
|---|---:|---|
| `20261017183537_seed_dlice_catalog.sql` | `20261017183537` | `seed_dlice_catalog` |
| `20261019184047_add_privacy_preserving_funnel_metrics.sql` | `20261019184047` | `add_privacy_preserving_funnel_metrics` |
| `20261019185240_atomic_payment_verification.sql` | `20261019185240` | `atomic_payment_verification` |
| `20261020195004_atomic_purchase_receiving_and_production_consumption.sql` | `20261020195004` | `atomic_purchase_receiving_and_production_consumption` |
| `20261020201601_branch_routed_online_checkout_capacity.sql` | `20261020201601` | `branch_routed_online_checkout_capacity` |
| `20261020201654_finance_refund_settlement_and_period_guards.sql` | `20261020201654` | `finance_refund_settlement_and_period_guards` |
| `20261020202830_atomic_recipe_version_activation.sql` | `20261020202830` | `atomic_recipe_version_activation` |
| `20261021151524_index_remaining_erp_foreign_keys.sql` | `20261021151524` | `index_remaining_erp_foreign_keys` |
| `20261022124132_stock_transfers_and_counts.sql` | `20261022124132` | `stock_transfers_and_counts` |
| `20261022130135_stock_transfer_approval_pick_reconcile.sql` | `20261022130135` | `stock_transfer_approval_pick_reconcile` |
| `20261124121053_atomic_admin_permission_audit.sql` | `20261124121053` | `atomic_admin_permission_audit` |
| `20261124121118_atomic_admin_profile_mutation_audit.sql` | `20261124121118` | `atomic_admin_profile_mutation_audit` |
| `20261124121124_atomic_branch_assignment_audit.sql` | `20261124121124` | `atomic_branch_assignment_audit` |
| `20261124134101_20261124193500_pos_checkout_lifecycle.sql` | `20261124134101` | `20261124193500_pos_checkout_lifecycle` |
| `20261128102000_executive_approval_center.sql` | `20261129104739` | `20261128102000_executive_approval_center` |
| `20261128103500_order_state_transition_atomic.sql` | `20261129104911` | `20261128103500_order_state_transition_atomic` |
| `20261129050000_menu_recipe_workflows.sql` | `20261129104916` | `20261129050000_menu_recipe_workflows` |
| `20261129151238_pos_refund_void_compensation_atomic.sql` | `20261129151238` | `pos_refund_void_compensation_atomic` |
| `20261203134000_pos_cash_preallocated_tender_finalization.sql` | `20261203140629` | `pos_cash_preallocated_tender_finalization` |

## Applied-only records

These applied records do not have a corresponding executable SQL source file in the current `supabase/migrations` tree:

| Applied version | Applied name | Recovery evidence |
|---|---|---|
| `20261129104922` | `20261129100000_order_management_workflows` | SQL recovered in `docs/audits/recovered-applied-migration-sql-2026-12-03.md` |
| `20261129104925` | `20261129153000_refund_request_atomic` | SQL recovered in `docs/audits/recovered-applied-migration-sql-2026-12-03.md` |

The recovery document is archival evidence only. Do not copy it back into the executable migration directory under the original versions or reapply it.

## Source-only file

- `supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql`

This file is not represented as a distinct applied migration record under its source version/name. It is an older broad RPC replacement and must not be replayed wholesale over the later POS implementation. The later narrow forward-fix and preallocated-tender finalization migrations are present in the applied history.

## Remaining adjudication work

1. Review the 18 preserved body divergences against Git commit history and deployed schema effects. Decide whether each source file is a later edit, an incomplete restoration, or a genuine historical drift; do not overwrite either side.
2. Classify the single source-only legacy file `20261129133000_pos_single_cash_tender_allocation.sql` only after its forward-fix lineage and schema effects are reviewed. It must not be replayed wholesale.
3. Keep the two applied-only SQL bodies in the archival recovery file; both normalized-match the database records. They are not executable migration sources.
4. Re-run the full inventory after the historical tender migration's source filename alignment is merged; the additive migration itself is already applied to staging.

The ledger-to-source/archive inventory is complete, but semantic parity for the 18 divergent bodies is still **BLOCKED for adjudication**. Do not use `supabase db push`, bulk apply, manual version inserts, or history rewrites to make the counts match.

## Historical tender gap

The seven known QA-DLICE-A cash-paid sales have a separate controlled repair path in migration `20261204151154_pos_historical_cash_tender_backfill_atomic`. It uses the sale's `business_date` for Finance posting, checks the closed-shift cash evidence and fiscal-period status, and writes tender, receipt snapshot, Finance journal, idempotency record, and audit event in one transaction. The migration is applied to staging as version `20261204151154` and passed disposable local Supabase replay; the backfill runner is integrated into the existing default-branch-dispatchable workflow `.github/workflows/staging-cashier-access-acceptance.yml` and requires `confirm_staging_mutations=true`; it has not yet been dispatched, so the seven transactional backfills remain unexecuted.
