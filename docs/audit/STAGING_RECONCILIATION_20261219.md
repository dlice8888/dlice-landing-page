# Staging Reconciliation — 2026-12-19

**Environment:** Supabase Staging `higoadrzxnhzbbwhdbmh`  
**Observed at:** 2026-12-19 18:19:25 UTC  
**Scope:** Read-only database reconciliation. No business rows, memberships, or balances were mutated.

## Executive result

Staging contains real POS and finance rows, but the end-to-end acceptance state is **PARTIAL / BLOCKED**. Payment settlement matching is internally consistent. Seven paid cash sales have no journal entry or receipt, 35 shifts remain open for more than seven days, standard-order payment rows contain duplicates, and no reseller-order, inventory-ledger, or production-batch rows exist.

## 1. Table counts

| Entity | Rows | Assessment |
|---|---:|---|
| Standard orders | 7 | Present; operational completion not proven |
| Order items | 21 | 3 per order |
| Payment records | 6 | 3 paid, 3 pending verification |
| Finance journal entries | 166 | All posted |
| POS sales | 130 | 107 paid, 23 pending |
| POS sale receipts | 100 | 7 paid cash sales missing receipts |
| Payment settlements | 66 | All status `matched` |
| Payment settlement items | 66 | All linked to a POS sale |
| Reseller sales orders | 0 | No reseller E2E transaction evidence |
| Inventory stock ledger | 0 | No stock-ledger E2E evidence |
| Production batches | 0 | No production E2E evidence |
| POS shifts | 47 | 35 open, 12 closed |
| POS shift-close snapshots | 4 | Only 4 of 12 closed shifts have a snapshot |
| Cash reconciliations | 0 | No cash reconciliation records |
| POS cash reconciliation snapshots | 0 | No cash reconciliation snapshots |

## 2. Standard order and payment reconciliation

All 7 orders have 3 order items; each order's item total matches its product subtotal of Rp220.000. All have operational status `received`, fulfillment status `unassigned`, and no business order number.

Payment records:
- Orders 1 and 2 each have two records for Rp220.000: one `paid` and one `pending_verification`. The pending record duplicates the paid amount and requires source-level disposition; it must not be counted as an additional collection.
- Order 3 has one paid Rp220.000 record.
- Order 5 has one pending-verification Rp220.000 record.
- Orders 4, 6, and 7 have no payment record and remain unpaid.

The six payment records comprise 3 paid and 3 pending-verification rows, Rp660.000 in each status bucket. None of these standard-order payment records is represented by a finance journal source in the current 166-entry journal set. These rows therefore do not establish Finance E6.

## 3. POS sales and finance journal reconciliation

POS sales by payment method/status:

| Status | Method | Sales | Sales total | Journal + receipt coverage |
|---|---|---:|---:|---|
| Paid | Bank transfer | 34 | Rp2.040.000 | 34/34 |
| Paid | Cash | 37 | Rp1.561.100 | 30/37 |
| Paid | Midtrans | 3 | Rp180.000 | 3/3 |
| Paid | QRIS | 33 | Rp1.980.000 | 33/33 |
| Pending | Bank transfer | 1 | Rp60.000 | No journal/receipt expected while pending |
| Pending | Midtrans | 22 | Rp1.320.000 | No journal/receipt expected while pending |

There are 100 `pos_sale_payment` journal entries for 100 distinct POS sale IDs, totalling Rp5.760.400. Each of those 100 sales has a POS receipt. The seven uncovered paid cash sales are each Rp100, total **Rp700**; none has a journal entry, receipt, or associated shift-close snapshot. Their shifts are closed. This is an evidenced reconciliation gap, not an inferred cash variance.

## 4. Settlement batch reconciliation

All 66 payment settlements have status `matched`. Each has a settlement item; all 66 item amounts match the linked POS sale totals, and all 66 settlement journal entries link to the settlement header and match its gross amount.

- 33 bank-transfer settlement items: Rp1.980.000.
- 33 QRIS settlement items: Rp1.980.000.
- Total settlement gross, net, item amount, and linked journal amount: **Rp3.960.000**.

These are settlement/clearing records. Do not add the Rp3.960.000 a second time to POS revenue when interpreting the journal total.

## 5. Shift and cash controls

There are 35 open shifts, all older than seven days, with combined expected cash of Rp4.960.000 and no counted-cash values. Twelve shifts are closed; only four have shift-close snapshots. There are zero rows in both `cash_reconciliations` and `pos_cash_reconciliation_snapshots`.

Do not auto-close these shifts or manufacture counted cash. They require an authorized operator to verify physical cash and source records before a close/reconciliation action.

## 6. Release and acceptance disposition

| Acceptance area | Status | Evidence / blocker |
|---|---|---|
| Standard order | PARTIAL | 7 orders and items exist; duplicate payment rows, missing Finance journal linkage, fulfillment unassigned |
| POS settlement | PARTIAL | 66/66 settlement batches and items reconcile |
| POS cash / shift close | GAP | 7 paid cash sales (Rp700) without journal/receipt; 35 stale open shifts; zero cash reconciliation rows |
| Finance E6 | BLOCKED | Source linkage for standard orders absent; cash gaps remain |
| Reseller E2E | NOT VERIFIED | 0 reseller sales orders |
| Inventory E2E | NOT VERIFIED | 0 stock ledger rows |
| Production E2E | NOT VERIFIED | 0 production batches |
| Tenant P01–P09 | BLOCKED | Latest executed candidate probe run failed Cashier preflight; P01 failed and P02–P09 did not execute |

### Tenant probe evidence

Run [#50522019867](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522019867) executed against candidate commit `540d9664cee15de20617e8de25f55e29c725c854`. The missing/invalid-auth contract probe passed for 287 actions and 574/574 requests. The tenant preflight resolved the Cashier secret to masked suffix `e1cd`, which had zero active Cashier memberships and zero valid Cashier branch assignments; P01 failed and P02–P09 were blocked. The verified Cashier account expected by the staging fixture ends in `e01b`. The Environment secret must be corrected and the acceptance workflow rerun against the latest PR head before tenant isolation can be accepted.

## 7. Safety and evidence boundaries

- This report is read-only evidence; no financial amounts, shift states, payment statuses, or membership rows were changed.
- Do not mark the seven missing cash sales reconciled without source evidence.
- Do not count pending payment records as collections.
- Do not treat matched settlement clearing as additional sales revenue.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` must remain unchanged until authenticated P01–P09 and E6 acceptance pass.
