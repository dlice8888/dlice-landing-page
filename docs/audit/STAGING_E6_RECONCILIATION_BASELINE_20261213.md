# Staging E6 reconciliation baseline — 2026-12-13

Project: higoadrzxnhzbbwhdbmh  
Staging SHA: 025072999bc84e23d5fa2509485ab709e45fae9b  
Method: read-only SQL inspection of persisted application tables. No transaction was created or mutated for this report.

## 1. Domain prerequisite counts

| Entity | Rows | E6 interpretation |
|---|---:|---|
| customer_price_policies | 0 | No active Standard buyer price policy evidence |
| orders | 7 | Existing legacy Standard orders only |
| order_items | 21 | 3 items per existing order |
| payment_records | 6 | Existing order-level payment rows |
| reseller_sales_orders | 0 | No reseller operational sales orders |
| reseller_sales_order_items | 0 | No reseller sales order lines |
| reseller_order_approvals | 0 | No reseller HQ payment approvals |
| hr_employee_records | 0 | No workforce employee onboarding records |
| production_batches | 0 | No production execution evidence |
| production_consumptions | 0 | No raw-material production consumption |
| stock_movements | 46 | Existing stock movements, not correlated to current online orders |
| payment_settlements | 66 | Existing settlement rows |
| payment_settlement_items | 66 | Existing settlement item rows |
| pos_sale_receipts | 100 | POS receipt snapshots, not proven linked to online orders |
| pos_sale_fulfillments | 123 | POS fulfillment rows, not proven linked to online orders |
| finance_journal_entries | 166 | 100 POS sale payment + 66 POS manual settlement journal rows |
| admin_audit_logs | 1,239 | Aggregate audit history; not proof of a complete order-specific audit chain |
| order_state_transition_events | 0 | No state transition events in this table |
| order_timeline_events | 0 | No order timeline events in this table |

## 2. Existing Standard Buyer order rows

All seven existing orders were created on 17 October 2026, have branch_id NULL and fulfillment_status=unassigned. Their payment statuses are:
- 3 paid orders with 5 payment records totalling IDR 1,100,000;
- 1 pending_verification order with 1 payment record totalling IDR 220,000;
- 3 unpaid orders with no payment records.

Receipt state:
- 3 orders have receipt_snapshot present and receipt_confirmed_version=1;
- 4 orders do not have receipt_snapshot and have no confirmed receipt version.

All seven orders remain operational_status=received and fulfillment_status=unassigned. No order has a branch assignment or a completed fulfillment chain. Per-order audit event counts are 7, 1, 2, 0, 0, 0, 0 respectively; there are no order_state_transition_events or order_timeline_events rows.

All 21 order items have price_policy_id=NULL, price_policy_version=NULL, price_snapshot=NULL, price_customer_type=NULL and price_scope=NULL. A nonzero order/payment count is not proof of current checkout or pricing integration.

## 3. Finance linkage boundary

The 166 journal rows are:
- source_type pos_sale_payment: 100 posted rows, total IDR 5,760,400;
- source_type pos_manual_settlement: 66 posted rows, total IDR 3,960,000.

The 66 payment settlements and 66 settlement items are POS settlement records. The existing six online order payment_records have zero matching payment_settlement_items by payment_record_id. Therefore these finance journal entries cannot be represented as reconciliation proof for the seven online orders.

## 4. E6 disposition

| Journey | Status | Missing proof |
|---|---|---|
| Standard Buyer | NOT E6 | Current active catalog, server price resolver, immutable policy snapshot, branch assignment, payment/receipt, fulfillment, stock/production, settlement, journal and order-linked audit evidence. |
| Reseller | NOT E6 | Authenticated reseller order, H-2 server cutoff, price-tier snapshot, proof upload, HQ approval, fulfillment, settlement and Finance reconciliation. |
| Owner/Workforce | NOT E6 | Employee record, job position, tenant/branch membership, least-privilege grants, authenticated allowed/denied browser actions and audit reconciliation. |

## 5. Safety and execution constraints

- Do not insert/update staging business tables directly to manufacture E6 evidence.
- Each positive test transaction must be created through the actual app/API and protected staging workflow using authorized identities.
- Do not treat existing POS sales, receipt counts, settlement counts or Finance journal totals as proof of a single end-to-end Standard Buyer or Reseller transaction.
- Keep TENANT_ISOLATION_RELEASED=false and PUBLIC_TENANT_ROUTING_RELEASED=false until authenticated P01–P09 and the complete public route acceptance pass.
- No production mutation was performed.
