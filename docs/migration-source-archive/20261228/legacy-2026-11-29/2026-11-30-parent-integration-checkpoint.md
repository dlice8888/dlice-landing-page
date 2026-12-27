# Parent integration checkpoint — 2026-11-30

## Canonical integration path

PR #164 remains the single parent integration path for Executive, POS, Order, Kitchen, Menu and Inventory. Its current integration branch is based on the live staging head `df0aa3a9e6131f1599f00c60b21de6596c37ebc4`. The merge commit `2bd12d4b153f1c5345822b37d3a2b51a8fb16ccf` reconciles the parent tree with that staging base. The current candidate head is checked separately by exact-head CI before merge.

## Child PR decisions

- **#143 checkout lifecycle:** its checkout lifecycle SQL regression test and contract test are carried into this parent. The migration is retained under the applied-history-compatible filename `20261124134101_20261124193500_pos_checkout_lifecycle.sql`; do not restore the old duplicate filename. Hold/resume, modifier and immutable-receipt Edge actions are included in the parent implementation.
- **#161 split tender:** not enabled. The legacy split RPC writes tender rows but does not establish verified provider intents/events and settlement lineage for each non-cash allocation. Keep the POS split-tender control disabled and fail closed until a single atomic checkout/fulfillment/receipt/payment workflow and authenticated reconciliation exist.
- **#162 POS/Executive workflows:** the parent implementation is canonical for the Executive Approval Center and Sales Monitor. Do not merge the child branch wholesale: it contains an overlapping Executive source path and the split-tender path still lacks fulfillment-aware payment reconciliation. Its distinct workflow modules and tests are reviewed against the parent rather than duplicated.
- **#163 Executive persistence:** superseded as a competing persistence design. Its `executive_approval_items` / `executive_command_center_snapshots` model must not be combined with the parent approval request/delegation/decision model without a separate feature-level requirement and migration plan.
- **#175 Procurement PO approval:** remains stacked on #164. Integrate only after parent exact-head checks pass and procurement database/runtime acceptance is available.

## CRM and audit

PR #176 is already merged to staging. CRM segmentation source, migration, adapter, pgTAP test, contract test and release note are carried into this branch. The disposable CRM workflow checks the segmentation RPC ACL and CRM pgTAP suite. Feature D10-F03 remains PARTIAL; authenticated UI E2E and reconciliation against real POS close, loyalty and consent data are still required.

The 189-feature acceptance matrix remains a six-gate evidence matrix. No feature is marked DONE without authenticated E6 workflow and reconciliation. Staging migration history and source filenames must be compared by applied version, not by legacy filename stem.

## Midtrans

PR #179 remains separate from this parent. Snap v4 token creation succeeds in staging, but the latest authenticated E2E has not observed an applied signed provider event. Do not mark payment paid or settlement reconciled until the sandbox card flow completes and the webhook signature is verified.

## Merge gate

Do not merge #164 until exact-head Free quality checks, full disposable migration replay, schema/function/RLS/ACL parity, authenticated POS E2E, and reconciliation evidence all pass. Keep release flags `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.
