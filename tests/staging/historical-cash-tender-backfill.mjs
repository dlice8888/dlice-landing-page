#!/usr/bin/env node
/**
 * One-shot, staging-only repair for the seven pre-identified historical cash sales.
 * All writes go through service-role-only atomic RPCs: tender/receipt/Finance backfill, then allowlisted historical cash reconciliation snapshot.
 * The RPC writes tender + immutable receipt + Finance journal + idempotency + audit atomically.
 */
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { serviceRoleHeaders } from "../runtime/supabase-api-key.mjs";

const PROJECT_URL = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const BRANCH_ID = "90000000-0000-4000-8000-000000000001";
const TENANT_ID = "00000000-0000-4000-8000-000000000001";
const CASHIER_ID = "378f02bc-2719-4b07-9107-4ce94299aa27";
const REFERENCE = "historical-cash-tender-backfill-2026-12-04";
const TARGETS = [
  { id: "a563f13d-5bfc-4c8a-b5c9-5854e491f2c8", code: "POS-QA-DLICE-A-20261025-B0F49B" },
  { id: "289613a8-29e2-4545-aefb-c5b70e229609", code: "POS-QA-DLICE-A-20261025-63E532" },
  { id: "10772b2d-c6c0-44f8-b2fe-2e9417a16dbe", code: "POS-QA-DLICE-A-20261025-5F8048" },
  { id: "9c9c35b1-7455-4f01-ba5c-67855d53d0bf", code: "POS-QA-DLICE-A-20261025-DB24A7" },
  { id: "8b0a6dd0-ba2c-4889-a951-95340e31afdf", code: "POS-QA-DLICE-A-20261025-B59E6F" },
  { id: "ba4f1628-b8a2-4652-8748-ab89926f8cbb", code: "POS-QA-DLICE-A-20261027-5DF7A0" },
  { id: "cbce8b2d-623b-45c8-9754-108903a02df9", code: "POS-QA-DLICE-A-20261129-6B9780" },
];

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/$/, "");
const key = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
assert.equal(base, PROJECT_URL, "Refusing to run outside the exact D'Lice staging project");
assert.equal(process.env.CONFIRM_STAGING_MUTATIONS, "true", "Explicit staging mutation confirmation is required");
assert.ok(key, "STAGING_SUPABASE_SERVICE_ROLE_KEY is required");
const headers = { ...serviceRoleHeaders(key), accept: "application/json" };

async function rows(table, filters, select = "*") {
  const url = new URL(`${base}/rest/v1/${table}`);
  url.searchParams.set("select", select);
  for (const [name, value] of Object.entries(filters)) url.searchParams.set(name, value);
  const response = await fetch(url, { headers });
  if (!response.ok) throw new Error(`Read ${table} failed: HTTP ${response.status}`);
  const value = await response.json();
  assert.ok(Array.isArray(value), `Expected array response from ${table}`);
  return value;
}

async function rpc(name, payload) {
  const response = await fetch(`${base}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { ...headers, "content-type": "application/json" },
    body: JSON.stringify(payload),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    const detail = typeof body.message === "string" ? body.message : "no error detail";
    throw new Error(`${name} failed HTTP ${response.status}: ${detail}`);
  }
  return body;
}

const evidence = {
  status: "running",
  project: "dlice-staging",
  migration: "20261204151154_pos_historical_cash_tender_backfill_atomic",
  branch_id: BRANCH_ID,
  tenant_id: TENANT_ID,
  actor_user_id: CASHIER_ID,
  reference: REFERENCE,
  transactions: [],
};

const branchRows = await rows("branches", { id: `eq.${BRANCH_ID}`, tenant_id: `eq.${TENANT_ID}` }, "id,tenant_id,code,status");
assert.equal(branchRows.length, 1, "QA-DLICE-A branch/tenant mapping must exist exactly once");
assert.equal(branchRows[0].code, "QA-DLICE-A");
assert.equal(branchRows[0].status, "active");

const sales = await rows("pos_sales", { id: `in.(${TARGETS.map(x => x.id).join(",")})` },
  "id,transaction_code,branch_id,shift_id,cashier_user_id,total_idr,payment_method,payment_status,business_date,paid_at");
assert.equal(sales.length, TARGETS.length, "All seven reviewed historical sales must exist");
const salesById = new Map(sales.map(sale => [sale.id, sale]));
const adjustments = await rows("finance_prior_period_adjustments", { sale_id: `in.(${TARGETS.map(x => x.id).join(",")})` },
  "id,tenant_id,branch_id,sale_id,original_business_date,original_period_reference,adjustment_period_id,posting_date,amount_idr,created_by,status,approved_by,approved_at,finance_journal_entry_id");
assert.equal(adjustments.length, TARGETS.length, "Seven Finance prior-period adjustment records are required");
const adjustmentBySale = new Map(adjustments.map(row => [row.sale_id, row]));
const approvals = await rows("executive_approval_requests", {
  entity_id: `in.(${adjustments.map(x => x.id).join(",")})`, category: "eq.finance_prior_period_adjustment", entity_type: "eq.finance_prior_period_adjustment",
}, "id,tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,required_roles,allow_self_approval,status,decided_by,source_version");
assert.equal(approvals.length, TARGETS.length, "Every adjustment must have a Finance Controller approval request");
const approvalByAdjustment = new Map(approvals.map(row => [row.entity_id, row]));
const decisions = await rows("executive_approval_decisions", { approval_id: `in.(${approvals.map(x => x.id).join(",")})` },
  "id,tenant_id,approval_id,actor_user_id,decision,source_version");
assert.equal(decisions.length, TARGETS.length, "Every adjustment must have an immutable approval decision");
const decisionByApproval = new Map(decisions.map(row => [row.approval_id, row]));
const periodIds = [...new Set(adjustments.map(x => x.adjustment_period_id))];
const periods = await rows("fiscal_periods", { id: `in.(${periodIds.join(",")})` }, "id,period_code,starts_on,ends_on,status");
const periodById = new Map(periods.map(row => [row.id, row]));

for (const target of TARGETS) {
  const sale = salesById.get(target.id);
  assert.ok(sale, `Missing reviewed sale ${target.id}`);
  assert.equal(sale.transaction_code, target.code, "Sale ID/code pairing changed; refusing mutation");
  assert.equal(sale.branch_id, BRANCH_ID);
  assert.equal(sale.cashier_user_id, CASHIER_ID);
  assert.equal(sale.payment_method, "cash");
  assert.equal(sale.payment_status, "paid");
  assert.equal(Number(sale.total_idr), 100);
  assert.ok(sale.business_date, "Historical business date is required");
  const adjustment = adjustmentBySale.get(sale.id);
  const approval = adjustment && approvalByAdjustment.get(adjustment.id);
  const decision = approval && decisionByApproval.get(approval.id);
  const adjustmentPeriod = adjustment && periodById.get(adjustment.adjustment_period_id);
  assert.ok(adjustment && ["approved", "posted"].includes(adjustment.status), "Approved adjustment record is required");
  assert.equal(adjustment.tenant_id, TENANT_ID); assert.equal(adjustment.branch_id, BRANCH_ID);
  assert.equal(adjustment.created_by, CASHIER_ID); assert.equal(adjustment.original_business_date, sale.business_date);
  assert.equal(Number(adjustment.amount_idr), Number(sale.total_idr)); assert.ok(adjustmentPeriod);
  assert.ok(adjustment.posting_date >= adjustmentPeriod.starts_on && adjustment.posting_date <= adjustmentPeriod.ends_on);
  if (adjustment.status === "approved") assert.equal(adjustmentPeriod.status, "open");
  assert.ok(approval && approval.status === "approved" && approval.allow_self_approval === false);
  assert.ok(approval.required_roles.includes("finance_controller")); assert.notEqual(approval.decided_by, CASHIER_ID);
  assert.ok(decision && decision.decision === "approve");
  assert.equal(decision.actor_user_id, approval.decided_by);
  assert.equal(Number(decision.source_version), Number(approval.source_version));
  assert.equal(adjustment.approved_by, approval.decided_by);

  const [shiftRows, pendingSales, itemRows, kdsRows, stockRows, tenderRows, receiptRows, journalRows, idemRows] = await Promise.all([
    rows("pos_shifts", { id: `eq.${sale.shift_id}`, branch_id: `eq.${BRANCH_ID}` },
      "id,branch_id,status,expected_cash_idr,counted_cash_idr,cash_variance_idr"),
    rows("pos_sales", { shift_id: `eq.${sale.shift_id}`, payment_status: "eq.pending" }, "id,shift_id,payment_status"),
    rows("pos_sale_items", { sale_id: `eq.${sale.id}` }, "id,sale_id"),
    rows("kitchen_tickets", { pos_sale_id: `eq.${sale.id}` }, "id,pos_sale_id"),
    rows("stock_movements", { reference_id: `eq.${sale.id}` }, "id,reference_id"),
    rows("pos_sale_tenders", { sale_id: `eq.${sale.id}` }, "id,sale_id,tender_sequence,payment_method,amount_idr,created_by,reference"),
    rows("pos_sale_receipts", { sale_id: `eq.${sale.id}` }, "id,sale_id,branch_id,receipt_version,snapshot,created_by"),
    rows("finance_journal_entries", { source_id: `eq.${sale.id}` },
      "id,entry_code,branch_id,source_type,source_id,entry_date,fiscal_period_id,amount_idr,status,debit_account,credit_account,created_by"),
    rows("pos_tender_idempotency_requests", { sale_id: `eq.${sale.id}` },
      "id,tenant_id,sale_id,idempotency_key,payload_fingerprint,response"),
  ]);

  assert.equal(shiftRows.length, 1, "Sale must map to exactly one shift");
  const shift = shiftRows[0];
  assert.equal(shift.status, "closed");
  assert.equal(Number(shift.expected_cash_idr), 100);
  assert.equal(Number(shift.counted_cash_idr), 100);
  assert.equal(Number(shift.cash_variance_idr), 0);
  assert.equal(pendingSales.length, 0, "Closed historical shift must not contain pending sales");
  assert.equal(itemRows.length, 1);
  assert.equal(kdsRows.length, 1);
  assert.equal(stockRows.length, 2);

  const alreadyFinalized = tenderRows.length === 1 && receiptRows.length === 1 &&
    journalRows.length === 1 && idemRows.length === 1;
  const pristine = tenderRows.length === 0 && receiptRows.length === 0 &&
    journalRows.length === 0 && idemRows.length === 0;
  assert.ok(pristine || alreadyFinalized,
    "Partial tender/receipt/Finance/idempotency state found; stop for manual reconciliation");
  assert.equal(adjustment.status, alreadyFinalized ? "posted" : "approved",
    "Adjustment and tender/receipt/Finance state must advance atomically");

  if (alreadyFinalized) {
    assert.equal(idemRows[0].idempotency_key, `historical-cash-adjustment-v1-${sale.id}`, "Existing completion must use the stable repair key");
    assert.equal(tenderRows[0].payment_method, "cash");
    assert.equal(Number(tenderRows[0].amount_idr), Number(sale.total_idr));
    assert.equal(journalRows[0].entry_code, `POSADJ-${sale.transaction_code.slice(0,42)}`);
    assert.equal(String(journalRows[0].entry_date), String(adjustment.posting_date));
    assert.equal(journalRows[0].fiscal_period_id, adjustment.adjustment_period_id);
  } else {
    const collision = await rows("finance_journal_entries", {
      entry_code: `eq.POSADJ-${sale.transaction_code.slice(0,42)}`
    }, "id,entry_code,source_id");
    assert.equal(collision.length, 0, "Finance entry code already belongs to another record");
  }

  evidence.transactions.push({
    sale_id: sale.id,
    transaction_code: sale.transaction_code,
    business_date: sale.business_date,
    amount_idr: Number(sale.total_idr),
    preflight: alreadyFinalized ? "already-finalized-idempotent-replay" : "pristine",
    item_count: itemRows.length,
    kds_ticket_count: kdsRows.length,
    stock_movement_count: stockRows.length,
    shift_id: sale.shift_id,
  });
}

for (const target of TARGETS) {
  const sale = salesById.get(target.id);
  const adjustment = adjustmentBySale.get(sale.id);
  const approval = approvalByAdjustment.get(adjustment.id);
  const decision = decisionByApproval.get(approval.id);
  const idempotencyKey = `historical-cash-adjustment-v1-${sale.id}`;
  const result = await rpc("pos_backfill_historical_cash_adjustment_atomic", {
    p_adjustment_id: adjustment.id,
    p_approval_id: approval.id,
    p_approval_decision_id: decision.id,
    p_actor_user_id: CASHIER_ID,
    p_idempotency_key: idempotencyKey,
    p_reference: REFERENCE,
  });
  assert.equal(result.saleId, sale.id);
    assert.equal(Number(result.allocatedTotalIdr), Number(sale.total_idr));
  assert.equal(String(result.businessDate), String(sale.business_date));
  assert.equal(String(result.financeEntryDate), String(adjustment.posting_date));
  assert.equal(result.adjustmentId, adjustment.id);
  assert.equal(result.approvalId, approval.id);
  assert.equal(result.approvalDecisionId, decision.id);

  const [tenders, receipts, journals, idem, audit] = await Promise.all([
    rows("pos_sale_tenders", { sale_id: `eq.${sale.id}` },
      "id,sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by,reference"),
    rows("pos_sale_receipts", { sale_id: `eq.${sale.id}` },
      "id,sale_id,branch_id,receipt_version,snapshot,created_by"),
    rows("finance_journal_entries", { source_id: `eq.${sale.id}` },
      "id,entry_code,branch_id,source_type,source_id,entry_date,fiscal_period_id,amount_idr,status,debit_account,credit_account,created_by"),
    rows("pos_tender_idempotency_requests", { sale_id: `eq.${sale.id}` },
      "id,tenant_id,sale_id,idempotency_key,payload_fingerprint,response"),
    rows("admin_audit_logs", {
      action: "eq.pos_historical_cash_prior_period_adjustment_posted",
      entity_id: `eq.${result.tenderId}`,
    }, "id,actor_user_id,action,entity_type,entity_id,metadata,created_at"),
  ]);

  assert.equal(tenders.length, 1, "Exactly one tender must be persisted");
  assert.equal(tenders[0].branch_id, BRANCH_ID);
  assert.equal(Number(tenders[0].tender_sequence), 1);
  assert.equal(tenders[0].payment_method, "cash");
  assert.equal(Number(tenders[0].amount_idr), Number(sale.total_idr));
  assert.equal(tenders[0].created_by, CASHIER_ID);
  assert.equal(receipts.length, 1, "Exactly one immutable receipt snapshot must be persisted");
  assert.equal(Number(receipts[0].receipt_version), 1);
  assert.equal(receipts[0].branch_id, BRANCH_ID);
  assert.equal(receipts[0].created_by, CASHIER_ID);
  assert.equal(receipts[0].snapshot.sale.id, sale.id);
  assert.equal(receipts[0].snapshot.tenders.length, 1);
  assert.equal(receipts[0].snapshot.tenders[0].id, tenders[0].id);
  assert.equal(receipts[0].snapshot.historical_backfill.reference, REFERENCE);
  assert.equal(receipts[0].snapshot.historical_backfill.adjustment_id, adjustment.id);
  assert.equal(receipts[0].snapshot.historical_backfill.approval_id, approval.id);
  assert.equal(receipts[0].snapshot.historical_backfill.approval_decision_id, decision.id);
  assert.equal(journals.length, 1, "Exactly one Finance journal must be persisted");
  assert.equal(journals[0].branch_id, BRANCH_ID);
  assert.equal(journals[0].source_type, "pos_sale_payment");
  assert.equal(journals[0].entry_code, `POSADJ-${sale.transaction_code.slice(0,42)}`);
  assert.equal(journals[0].fiscal_period_id, adjustment.adjustment_period_id);
  assert.equal(String(journals[0].entry_date), String(adjustment.posting_date),
    "Finance journal must use the authorized adjustment posting date");
  assert.equal(Number(journals[0].amount_idr), Number(sale.total_idr));
  assert.equal(journals[0].status, "posted");
  assert.equal(journals[0].debit_account, "Cash on Hand");
  assert.equal(journals[0].credit_account, "Sales Revenue");
  assert.equal(journals[0].created_by, CASHIER_ID);
  assert.equal(idem.length, 1, "Exactly one idempotency record must be persisted");
  assert.equal(idem[0].idempotency_key, idempotencyKey);
  assert.equal(audit.length, 1, "Exactly one historical tender audit event must be persisted");
  assert.equal(audit[0].actor_user_id, CASHIER_ID);
  assert.equal(audit[0].entity_type, "pos_sale_tender");
  assert.equal(audit[0].entity_id, tenders[0].id);
  assert.equal(audit[0].metadata.sale_id, sale.id);
  assert.equal(String(audit[0].metadata.business_date), String(sale.business_date));
  const closedShiftAfter = await rows("pos_shifts", { id: `eq.${sale.shift_id}`, branch_id: `eq.${BRANCH_ID}` },
    "id,status,expected_cash_idr,counted_cash_idr,cash_variance_idr");
  assert.equal(closedShiftAfter.length, 1);
  assert.equal(closedShiftAfter[0].status, "closed");
  assert.equal(Number(closedShiftAfter[0].expected_cash_idr), Number(sale.total_idr));
  assert.equal(Number(closedShiftAfter[0].counted_cash_idr), Number(sale.total_idr));
  assert.equal(Number(closedShiftAfter[0].cash_variance_idr), 0);

  evidence.transactions.find(x => x.sale_id === sale.id).result = {
    tender_id: tenders[0].id,
    receipt_id: receipts[0].id,
    finance_journal_id: journals[0].id,
    finance_entry_date: journals[0].entry_date,
    idempotency_key: idempotencyKey,
    audit_event_id: audit[0].id,
    idempotent_replay: result.idempotentReplay === true,
    verified: true,
  };
  console.log(`PASS historical cash tender/receipt/Finance/audit ${sale.transaction_code}`);
}

// Reconstruct the cash reconciliation snapshot only after all seven
// tender/receipt/Finance repairs have been verified. The RPC is allowlisted
// to these seven historical sales and does not mutate the closed shift ledger.
const reconciledShifts = new Set();
for (const item of evidence.transactions) {
  if (reconciledShifts.has(item.shift_id)) continue;
  reconciledShifts.add(item.shift_id);
  const result = await rpc("pos_reconcile_historical_cash_shift_atomic", {
    p_shift_id: item.shift_id,
    p_reference: REFERENCE,
  });
  assert.equal(result.shiftId, item.shift_id);
  assert.equal(result.saleId, item.sale_id);
  assert.ok(result.shiftCloseSnapshotId, "A historical shift-close snapshot must be persisted");
  assert.equal(Number(result.expectedCashIdr), 100);
  assert.equal(Number(result.countedCashIdr), 100);
  assert.equal(Number(result.varianceIdr), 0);

  const [snapshots, closeSnapshots, audit] = await Promise.all([
    rows("pos_cash_reconciliation_snapshots", { shift_id: `eq.${item.shift_id}` },
      "id,tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot,reason"),
    rows("pos_shift_close_snapshots", { shift_id: `eq.${item.shift_id}` },
      "id,tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot"),
    rows("admin_audit_logs", {
      action: "eq.pos_historical_cash_reconciliation_reconstructed",
      entity_id: `eq.${result.snapshotId}`,
    }, "id,actor_user_id,action,entity_type,entity_id,metadata,created_at"),
  ]);
  assert.equal(snapshots.length, 1, "Exactly one historical cash reconciliation snapshot must exist");
  assert.equal(snapshots[0].tenant_id, TENANT_ID);
  assert.equal(snapshots[0].branch_id, BRANCH_ID);
  assert.equal(snapshots[0].actor_user_id, CASHIER_ID);
  assert.equal(Number(snapshots[0].expected_cash_idr), 100);
  assert.equal(Number(snapshots[0].counted_cash_idr), 100);
  assert.equal(Number(snapshots[0].variance_idr), 0);
  assert.equal(snapshots[0].ledger_snapshot.saleId, item.sale_id);
  assert.equal(closeSnapshots.length, 1, "Exactly one historical shift-close snapshot must exist");
  assert.equal(closeSnapshots[0].id, result.shiftCloseSnapshotId);
  assert.equal(closeSnapshots[0].tenant_id, TENANT_ID);
  assert.equal(closeSnapshots[0].branch_id, BRANCH_ID);
  assert.equal(closeSnapshots[0].actor_user_id, CASHIER_ID);
  assert.equal(Number(closeSnapshots[0].expected_cash_idr), 100);
  assert.equal(Number(closeSnapshots[0].counted_cash_idr), 100);
  assert.equal(Number(closeSnapshots[0].variance_idr), 0);
  assert.equal(closeSnapshots[0].ledger_snapshot.saleId, item.sale_id);
  assert.equal(Number(snapshots[0].ledger_snapshot.kdsTicketCount), 1);
  assert.equal(Number(snapshots[0].ledger_snapshot.stockMovementCount), 2);
  assert.equal(Number(snapshots[0].ledger_snapshot.tenderCount), 1);
  assert.equal(Number(snapshots[0].ledger_snapshot.receiptCount), 1);
  assert.equal(Number(snapshots[0].ledger_snapshot.financeJournalCount), 1);
  assert.equal(audit.length, 1, "Historical cash reconciliation must have one audit event");
  assert.equal(audit[0].actor_user_id, CASHIER_ID);
  assert.equal(audit[0].entity_id, result.snapshotId);
  item.cash_reconciliation = {
    snapshot_id: result.snapshotId,
    variance_idr: 0,
    idempotent_replay: result.idempotentReplay === true,
    verified: true,
  };
}
assert.equal(reconciledShifts.size, 7, "All seven historical shifts must be reconciled exactly once");

assert.equal(evidence.transactions.length, 7);
assert.ok(evidence.transactions.every(item => item.result?.verified));
evidence.status = "PASS";
evidence.completed_at = new Date().toISOString();
await mkdir("artifacts", { recursive: true });
await writeFile("artifacts/historical-cash-tender-backfill-evidence.json", JSON.stringify(evidence, null, 2));
console.log("PASS: all seven historical cash sales have one tender, one receipt, one Finance journal in the approved adjustment period, one approval-bound idempotency record, one audit event, and one cash reconciliation snapshot per shift.");
