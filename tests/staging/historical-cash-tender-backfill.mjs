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
const FINANCE_APPROVAL_REFERENCE = (process.env.FINANCE_CONTROLLER_APPROVAL_REFERENCE || "").trim();
const FINANCE_CONTROLLER_USER_ID = (process.env.FINANCE_CONTROLLER_USER_ID || "").trim();
const FISCAL_PERIOD_ID = (process.env.FINANCE_FISCAL_PERIOD_ID || "").trim();
const APPROVED_POSTING_DATE = (process.env.FINANCE_APPROVED_POSTING_DATE || "").trim();
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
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
assert.match(FINANCE_APPROVAL_REFERENCE, /^[A-Za-z0-9][A-Za-z0-9._:/-]{5,119}$/,
  "Finance Controller approval reference is required");
assert.match(FINANCE_CONTROLLER_USER_ID, UUID, "Finance Controller user UUID is required");
assert.match(FISCAL_PERIOD_ID, UUID, "Approved OPEN fiscal period UUID is required");
assert.match(APPROVED_POSTING_DATE, /^\\d{4}-\\d{2}-\\d{2}$/, "Approved YYYY-MM-DD posting date is required");
assert.equal(new Date(`${APPROVED_POSTING_DATE}T00:00:00.000Z`).toISOString().slice(0,10), APPROVED_POSTING_DATE,
  "Approved posting date must be a real calendar date");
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
  finance_controller_approval_reference: FINANCE_APPROVAL_REFERENCE,
  finance_controller_user_id: FINANCE_CONTROLLER_USER_ID,
  fiscal_period_id: FISCAL_PERIOD_ID,
  approved_posting_date: APPROVED_POSTING_DATE,
  transactions: [],
};

const branchRows = await rows("branches", { id: `eq.${BRANCH_ID}`, tenant_id: `eq.${TENANT_ID}` }, "id,tenant_id,code,status");
assert.equal(branchRows.length, 1, "QA-DLICE-A branch/tenant mapping must exist exactly once");
assert.equal(branchRows[0].code, "QA-DLICE-A");
assert.equal(branchRows[0].status, "active");

// Require an approved OPEN period and an independent Finance Controller assignment.
const periods = await rows("fiscal_periods", {
  id: `eq.${FISCAL_PERIOD_ID}`,
  status: "eq.open",
}, "id,period_code,starts_on,ends_on,status");
assert.equal(periods.length, 1, "Finance-approved fiscal period must exist exactly once and be OPEN");
const financePeriod = periods[0];
assert.ok(APPROVED_POSTING_DATE >= financePeriod.starts_on && APPROVED_POSTING_DATE <= financePeriod.ends_on,
  "Approved posting date must fall inside the selected OPEN fiscal period");

const controllerMemberships = await rows("tenant_memberships", {
  tenant_id: `eq.${TENANT_ID}`,
  user_id: `eq.${FINANCE_CONTROLLER_USER_ID}`,
  status: "eq.active",
}, "id,tenant_id,user_id,role,status");
assert.equal(controllerMemberships.length, 1, "Finance Controller must have one active tenant membership");
assert.notEqual(FINANCE_CONTROLLER_USER_ID, CASHIER_ID, "Approval must be independent from the cashier");

const controllerPositions = await rows("job_positions", {
  code: "eq.finance_controller",
  is_active: "eq.true",
}, "id,code,is_active");
assert.equal(controllerPositions.length, 1, "Active Finance Controller position must exist");
const assignments = await rows("branch_assignments", {
  user_id: `eq.${FINANCE_CONTROLLER_USER_ID}`,
  branch_id: `eq.${BRANCH_ID}`,
  employment_status: "eq.active",
}, "id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on");
const effectiveAssignments = assignments.filter((a) =>
  a.job_position_id === controllerPositions[0].id &&
  a.starts_on <= APPROVED_POSTING_DATE &&
  (!a.ends_on || a.ends_on >= APPROVED_POSTING_DATE)
);
assert.equal(effectiveAssignments.length, 1, "Approver must have exactly one effective Finance Controller assignment on QA-DLICE-A");

const sales = await rows("pos_sales", { id: `in.(${TARGETS.map(x => x.id).join(",")})` },
  "id,transaction_code,branch_id,shift_id,cashier_user_id,total_idr,payment_method,payment_status,business_date,paid_at");
assert.equal(sales.length, TARGETS.length, "All seven reviewed historical sales must exist");
const salesById = new Map(sales.map(sale => [sale.id, sale]));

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

  const [shiftRows, itemRows, kdsRows, stockRows, tenderRows, receiptRows, journalRows, idemRows] = await Promise.all([
    rows("pos_shifts", { id: `eq.${sale.shift_id}`, branch_id: `eq.${BRANCH_ID}` },
      "id,branch_id,status,expected_cash_idr,counted_cash_idr,cash_variance_idr"),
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
  assert.equal(itemRows.length, 1);
  assert.equal(kdsRows.length, 1);
  assert.equal(stockRows.length, 2);

  const alreadyFinalized = tenderRows.length === 1 && receiptRows.length === 1 &&
    journalRows.length === 1 && idemRows.length === 1;
  const pristine = tenderRows.length === 0 && receiptRows.length === 0 &&
    journalRows.length === 0 && idemRows.length === 0;
  assert.ok(pristine || alreadyFinalized,
    "Partial tender/receipt/Finance/idempotency state found; stop for manual reconciliation");

  if (alreadyFinalized) {
    assert.equal(idemRows[0].idempotency_key, `historical-cash-v1-${sale.id}`, "Existing completion must use the stable repair key");
    assert.equal(tenderRows[0].payment_method, "cash");
    assert.equal(Number(tenderRows[0].amount_idr), Number(sale.total_idr));
    assert.equal(journalRows[0].entry_code, `POSPAY-${sale.transaction_code.slice(0,45)}`);
  } else {
    const collision = await rows("finance_journal_entries", {
      entry_code: `eq.POSPAY-${sale.transaction_code.slice(0,45)}`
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
  const idempotencyKey = `historical-cash-v1-${sale.id}`;

  const approvalRows = await rows("executive_approval_requests", {
    tenant_id: `eq.${TENANT_ID}`,
    category: "eq.finance",
    entity_type: "eq.historical_cash_tender_backfill",
    entity_id: `eq.${sale.id}`,
    branch_id: `eq.${BRANCH_ID}`,
    reason: `eq.${FINANCE_APPROVAL_REFERENCE}`,
    status: "eq.approved",
    decided_by: `eq.${FINANCE_CONTROLLER_USER_ID}`,
    allow_self_approval: "eq.false",
  }, "id,tenant_id,category,entity_type,entity_id,branch_id,reason,required_roles,allow_self_approval,status,decided_by,version");
  assert.equal(approvalRows.length, 1,
    "Each historical sale must have one approved Finance Controller request in the approval ledger");
  const approval = approvalRows[0];
  assert.ok(Array.isArray(approval.required_roles) && approval.required_roles.includes("finance_controller"),
    "Approval request must require the Finance Controller role");
  const approvalDecisions = await rows("executive_approval_decisions", {
    tenant_id: `eq.${TENANT_ID}`,
    approval_id: `eq.${approval.id}`,
    actor_user_id: `eq.${FINANCE_CONTROLLER_USER_ID}`,
    decision: "eq.approve",
  }, "id,tenant_id,approval_id,actor_user_id,decision,reason,source_version");
  assert.equal(approvalDecisions.length, 1,
    "Finance Controller approval must have one persisted approve decision");
  assert.ok(approvalDecisions[0].reason.trim().length >= 8,
    "Finance Controller approval decision must include a substantive reason");

  const result = await rpc("pos_backfill_historical_cash_tender_approved_atomic", {
    p_tenant_id: TENANT_ID,
    p_branch_id: BRANCH_ID,
    p_actor_user_id: CASHIER_ID,
    p_sale_id: sale.id,
    p_idempotency_key: idempotencyKey,
    p_reference: REFERENCE,
    p_finance_controller_approval_reference: FINANCE_APPROVAL_REFERENCE,
    p_finance_controller_user_id: FINANCE_CONTROLLER_USER_ID,
    p_fiscal_period_id: FISCAL_PERIOD_ID,
    p_approved_posting_date: APPROVED_POSTING_DATE,
  });
  assert.equal(result.saleId, sale.id);
  assert.equal(result.paymentStatus, "paid");
  assert.equal(Number(result.allocatedTotalIdr), Number(sale.total_idr));
  assert.equal(String(result.businessDate), String(sale.business_date));
  assert.equal(String(result.financeEntryDate), APPROVED_POSTING_DATE);
  assert.equal(String(result.fiscalPeriodId), FISCAL_PERIOD_ID);
  assert.equal(result.financeApprovalReference, FINANCE_APPROVAL_REFERENCE);
  assert.equal(String(result.financeControllerUserId), FINANCE_CONTROLLER_USER_ID);
  assert.equal(String(result.financeApprovalRequestId), approval.id);

  const [tenders, receipts, journals, idem, audit, financeApprovalAudit] = await Promise.all([
    rows("pos_sale_tenders", { sale_id: `eq.${sale.id}` },
      "id,sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by,reference"),
    rows("pos_sale_receipts", { sale_id: `eq.${sale.id}` },
      "id,sale_id,branch_id,receipt_version,snapshot,created_by"),
    rows("finance_journal_entries", { source_id: `eq.${sale.id}` },
      "id,entry_code,branch_id,source_type,source_id,entry_date,fiscal_period_id,amount_idr,status,debit_account,credit_account,created_by"),
    rows("pos_tender_idempotency_requests", { sale_id: `eq.${sale.id}` },
      "id,tenant_id,sale_id,idempotency_key,payload_fingerprint,response"),
    rows("admin_audit_logs", {
      action: "eq.pos_historical_cash_tender_backfilled",
      entity_id: `eq.${result.tenderId}`,
    }, "id,actor_user_id,action,entity_type,entity_id,metadata,created_at"),
    rows("admin_audit_logs", {
      action: "eq.finance.historical_cash_tender.adjustment_authorized",
      entity_type: "eq.pos_sale",
      entity_id: `eq.${sale.id}`,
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
  assert.equal(receipts[0].snapshot.historical_backfill.finance_controller_approval_reference, FINANCE_APPROVAL_REFERENCE);
  assert.equal(receipts[0].snapshot.historical_backfill.finance_controller_user_id, FINANCE_CONTROLLER_USER_ID);
  assert.equal(receipts[0].snapshot.historical_backfill.finance_controller_approval_request_id, approval.id);
  assert.equal(receipts[0].snapshot.historical_backfill.fiscal_period_id, FISCAL_PERIOD_ID);
  assert.equal(receipts[0].snapshot.historical_backfill.approved_posting_date, APPROVED_POSTING_DATE);
  assert.equal(journals.length, 1, "Exactly one Finance journal must be persisted");
  assert.equal(journals[0].branch_id, BRANCH_ID);
  assert.equal(journals[0].source_type, "pos_sale_payment");
  assert.equal(journals[0].entry_code, `POSPAY-${sale.transaction_code.slice(0,45)}`);
  assert.equal(String(journals[0].entry_date), APPROVED_POSTING_DATE,
    "Finance journal must use the explicit Finance-approved posting date");
  assert.equal(journals[0].fiscal_period_id, FISCAL_PERIOD_ID,
    "Finance journal must reference the exact approved OPEN period");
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
  assert.equal(financeApprovalAudit.length, 1, "Finance Controller approval must produce exactly one audit event");
  assert.equal(financeApprovalAudit[0].actor_user_id, FINANCE_CONTROLLER_USER_ID);
  assert.equal(financeApprovalAudit[0].metadata.finance_controller_approval_reference, FINANCE_APPROVAL_REFERENCE);
  assert.equal(financeApprovalAudit[0].metadata.finance_approval_request_id, approval.id);
  assert.equal(financeApprovalAudit[0].metadata.fiscal_period_id, FISCAL_PERIOD_ID);
  assert.equal(String(financeApprovalAudit[0].metadata.approved_posting_date), APPROVED_POSTING_DATE);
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
    source_business_date: sale.business_date,
    finance_entry_date: journals[0].entry_date,
    fiscal_period_id: journals[0].fiscal_period_id,
    finance_approval_reference: FINANCE_APPROVAL_REFERENCE,
    finance_approval_request_id: approval.id,
    finance_approval_audit_event_id: financeApprovalAudit[0].id,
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
console.log("PASS: all seven historical cash sales have one tender, one receipt, one business-date Finance journal, one idempotency record, one backfill audit event, and one cash reconciliation snapshot per shift.");
