# Staging SQL migration provenance — 2026-12-04

Scope: Supabase staging project `higoadrzxnhzbbwhdbmh`, Git ref `staging`, inspected against commit `96e6c50f74f8d362043bb2068f75f1460a500409`.

## Reconciled counts

- Applied records in `supabase_migrations.schema_migrations`: **117**
- SQL files under `supabase/migrations` in the staging tree: **113**
- Name/alias heuristic pairs: **115 applied records**
- Applied-only records: **2**
- Source-only files: **1**
- Full exact body reconciliation: **PARTIAL**. The counts and alias pairs are not proof that every stored SQL statement is byte-for-byte equivalent to its source file.

No migration was applied, deleted, renamed, marked applied, or bulk-replayed during this inspection.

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

## Remaining exact-reconciliation work

1. Extract every applied `statements[]` body from the staging migration ledger and every source file from the exact staging commit.
2. Normalize only transport-level differences (UTF-8/BOM and line endings); do not strip SQL comments or rewrite SQL tokens before retaining a raw hash.
3. Compute raw and normalized hashes for every source file and applied record; produce a one-to-many mapping where duplicates exist.
4. Compare the two recovered applied-only bodies against the archived SQL text, retaining raw hashes and exact source line ranges.
5. Verify the source-only legacy migration against the forward-fix lineage, then classify it as superseded/never applied only when the full body and schema effects prove that conclusion.
6. Repeat the inventory after the proposed new migration has been applied through the reviewed staging migration process.

Until those steps pass, migration provenance remains **PARTIAL**. Do not use `supabase db push`, bulk apply, manual version inserts, or history rewrites to make the counts match.

## Historical tender gap

The seven known QA-DLICE-A cash-paid sales have a separate controlled repair path in migration `20261204150000_pos_historical_cash_tender_backfill_atomic`. It uses the sale's `business_date` for Finance posting, checks the closed-shift cash evidence and fiscal-period status, and writes tender, receipt snapshot, Finance journal, idempotency record, and audit event in one transaction. The migration and runner are proposed source only until reviewed, replayed, and executed through the protected staging workflow.
