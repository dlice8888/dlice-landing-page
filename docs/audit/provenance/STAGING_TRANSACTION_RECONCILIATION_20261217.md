# Staging transaction reconciliation snapshot — 2026-12-17

## Scope and safety
- Supabase project: `higoadrzxnhzbbwhdbmh` (staging).
- Read-only SQL verification only. No DML, migration replay, fixture mutation, or production access was performed.
- This is a point-in-time reconciliation snapshot, not E6 acceptance.

## Migration history
| Measure | Observed |
|---|---:|
| Source migration SQL files at staging HEAD 553e0b4e | 163 |
| Applied migration history rows | 163 |
| Distinct applied versions | 163 |
| Source migration versions matching applied history | 163/163 |

Version parity does not prove SQL-body equivalence, migration dependency order, or that replay from a clean database succeeds.

## Tenant security posture
| Measure | Observed |
|---|---:|
| Public base tables | 253 |
| Public base tables with RLS enabled | 253 |

RLS being enabled is not proof that policies are correct, tenant-isolated, or safe for each role.

## Operational data volumes
| Table | Rows |
|---|---:|
| orders | 7 |
| order_items | 21 |
| order_timeline_events | 0 |
| order_notification_outbox | 0 |
| online_order_idempotency | 0 |
| payment_records | 6 |
| payment_settlements | 66 |
| payment_settlement_items | 66 |
| pos_payment_intents | 21 |
| pos_manual_payment_submissions | 67 |
| pos_manual_payment_decisions | 67 |
| purchase_requisitions | 0 |
| purchase_orders | 0 |
| purchase_receipts | 0 |
| production_batches | 0 |
| production_consumptions | 0 |
| production_batch_outputs | 0 |
| finished_goods_movements | 0 |
| hr_employee_records | 0 |
| finance_journal_entries | 166 |
| cash_reconciliations | 0 |
| pos_cash_reconciliation_snapshots | 0 |

## Payment and Finance reconciliation
| Check | Observed |
|---|---:|
| Payment records without settlement item | 6 |
| Orders without payment record | 3 |
| Settlement items without payment record | 0 |
| Settlement items without parent settlement | 0 |
| Matched settlements | 66 |
| Non-matched settlements | 0 |
| Approved manual submissions without settlement item | 1 |
| Paid POS sales without journal entry | 7 |
| Amount of paid POS sales missing journal | Rp 700 |
| Journal entries not posted/reconciled | 0 |
| Journal entries with non-positive amount | 0 |

### Amount cross-checks
| Source | Amount |
|---|---:|
| Payment settlement items | Rp 3.960.000 |
| Payment settlement gross | Rp 3.960.000 |
| Payment settlement net | Rp 3.960.000 |
| Manual settlement journal | Rp 3.960.000 |
| Total POS sales | Rp 7.141.100 |
| Paid POS sales | Rp 5.761.100 |
| POS sale payment journal | Rp 5.760.400 |
| Difference: paid POS sales vs POS sale journal | Rp 700 |

The 66 matched settlement rows and their manual-settlement journal amount reconcile at Rp 3.960.000. The POS sale payment journal is short by Rp 700 across seven paid sales. Six online payment records lack settlement items, three orders lack payment records, and one approved manual payment submission lacks a settlement item. These are open reconciliation exceptions; do not manufacture settlement or journal rows to force parity.

## Order state snapshot
| Status dimension | Value | Rows |
|---|---|---:|
| Payment | paid | 3 |
| Payment | pending_verification | 1 |
| Payment | unpaid | 3 |
| Operational | received | 7 |
| Fulfillment | unassigned | 7 |

Order/payment/fulfillment statuses remain separate. All seven orders being operationally received while fulfillment remains unassigned requires workflow-level review.

## CI evidence
- Workflow run `50086982619` on HEAD `553e0b4e69da60b8de4a4d6d0d90176637a963ec` concluded `failure`.
- The run returned zero jobs; therefore it provides no passing test evidence and must not be reported as PASS.

## Release decision
- Finance reconciliation: **BLOCKED** by the seven paid-sale journal gaps (Rp 700), six payment-record settlement gaps, three orders without payment records, and one approved manual submission without settlement.
- E6: **NOT VERIFIED**. No authenticated browser transaction was executed and reconciled in this snapshot.
- P01–P09: **NOT VERIFIED** by this snapshot.
- Do not set `TENANT_ISOLATION_RELEASED` or `PUBLIC_TENANT_ROUTING_RELEASED` to true.
- No migration replay or production mutation is authorized by this report.


## Exception classification refinement
- Of the 6 payment records without settlement items, 3 are `paid` totaling Rp 660.000 and 3 are `pending_verification` totaling Rp 660.000.
- The 3 orders without payment records are all `unpaid`, totaling Rp 660.000; they are not classified as missing paid-payment evidence.
- The single approved manual bank-transfer submission without a settlement item is Rp 60.000.
