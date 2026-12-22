# Inventory v2 — Bin Transfer Lifecycle

This change adds a controlled cross-branch warehouse/bin transfer workflow on top of the Inventory v2 append-only stock ledger.

## State machine

`draft → approved → picked → shipped → received → reconciled`

- Draft creation records the source and destination tenant/branch/warehouse/bin, item quantities, source UOM, requester, idempotency fingerprint, and an audit event.
- Approval requires a different actor from the requester and reserves source-bin Available stock into the Reserved bucket.
- Picked records the warehouse hand-off without changing stock.
- Shipped moves Reserved stock into the source-bin In Transit bucket.
- Received removes the In Transit quantity at the source and posts Available quantity at the destination bin.
- Reconciled closes the transfer after the destination receipt has been recorded.

All stock deltas go through `inventory_post_stock_ledger`; no direct ledger writes or balance mutations are introduced. Each stage uses deterministic per-transfer/per-item idempotency keys. Database checks validate both branches and both warehouse/bin scopes, and branch authorization is checked again in the RPC.

## Security and accounting boundaries

- SECURITY DEFINER RPCs use an empty search_path and are executable only by service_role.
- The Edge Function authenticates the caller, requires active inventory permission and branch authorization for both ends of the transfer, and derives the actor from the verified Auth user.
- service_role has SELECT-only access to transfer tables; writes occur only through the RPCs. Transfer lifecycle events are append-only.
- The approval step enforces maker/checker separation.
- Transfers are full-quantity only. Partial receipt, damage, discrepancy, rejection after reservation, and cancellation/compensation are not implemented by this migration; they require a separate audited exception workflow.
- No legacy balances are copied, no opening balances are posted, and no Staging migration is applied by this PR.

## Edge actions

The `inventory-operations` function accepts:

- `create-bin-transfer`: source branch is `branch_id`; body contains destination branch, both warehouse/bin IDs, item list, transfer number and idempotency key.
- `transition-bin-transfer`: body contains `transfer_id` and one of `approve`, `pick`, `ship`, `receive`, or `reconcile`.

## Acceptance required

- Exact-head disposable migration replay and pgTAP contract execution.
- Authenticated source and destination branch positive-path tests.
- Negative tests for cross-tenant, unauthorized branch, missing inventory permission, requester self-approval, insufficient Available stock, invalid state transition, duplicate idempotency key with altered payload, and repeated transition.
- Verify ledger deltas and transfer events reconcile per item across source Available/Reserved/In Transit and destination Available buckets.
- P01–P09 and database reconciliation before any E6 declaration.
