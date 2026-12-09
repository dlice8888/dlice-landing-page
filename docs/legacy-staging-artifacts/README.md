# Retired staging cash-tender backfill

The original one-off backfill script is retained here for provenance only and is not executable from any active workflow.

**Do not run it.** The database RPC checks that the fiscal period is OPEN, but the script/RPC path does not prove a separate Finance Controller approval. The prior cashier workflow also invoked it automatically after a successful Cashier access test; that coupling has been removed.

A replacement is blocked until all of the following exist and are independently reviewed:

1. An authenticated Finance Controller identity with active Finance tenant membership and the active Head Office assignment at `DLC-HQ`.
2. An explicit approval record identifying the exact historical sales, amounts, tenant, branch, and open fiscal period.
3. An audited server-side approval action and atomic one-time consumption by the backfill RPC.
4. A manual staging-only workflow requiring explicit confirmation and verifying the approval record and period status immediately before execution.
5. End-to-end reconciliation of tender, receipt, settlement, cash ledger, and general ledger without duplicate writes.

No historical cash tender backfill was run during the role-based identity refactor. Production remains untouched.
