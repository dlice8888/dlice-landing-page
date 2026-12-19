import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const start = edge.indexOf('if (action === "erp-reconcile-pos-sale")');
const end = edge.indexOf('if (action === "erp-list-sales")', start);
const handler = edge.slice(start, end);

test("POS reconciliation reads actual tender, immutable receipt, shift and cash reconciliation evidence", () => {
  assert.ok(start >= 0 && end > start, "POS reconciliation action must exist");
  for (const table of ["pos_sale_tenders", "pos_sale_receipts", "pos_shifts", "cash_reconciliations", "stock_movements", "admin_audit_logs"]) {
    assert.match(handler, new RegExp('from\\("' + table + '"\\)'));
  }
  assert.match(handler, /tender_total_idr/);
  assert.match(handler, /tender_source: tenderRows\.length \? "pos_sale_tenders" : "missing_tender_rows"/);
  assert.match(handler, /tenderMatchesSaleTotal = tenderRows\.length > 0 && tenderTotal === Number\(sale\.total_idr\)/);
  assert.match(handler, /immutable_receipt_present: Boolean\(receiptResult\.data\?\.id\)/);
  assert.match(handler, /cash_reconciliation_count:/);
  assert.match(handler, /reconciliation_evidence: reconciliationEvidence/);
});

test("POS reconciliation never infers an actual tender allocation from the sale payment_method", () => {
  assert.match(handler, /tenderRows\.reduce/);
  assert.doesNotMatch(handler, /tenderRows\.length\s*\?\s*tenderRows[\s\S]{0,120}:\s*Number\(sale\.total_idr\)/);
  assert.match(handler, /"missing_tender_rows"/);
});

test("POS reconciliation restricts Finance journal details to Owner or Finance permission", () => {
  assert.match(handler, /const includeFinance = isOwner \|\| hasPerm\("finance"\)/);
  assert.match(handler, /if \(includeFinance\) \{/);
  assert.match(handler, /finance_details_authorized: includeFinance/);
  assert.match(handler, /finance_journal_entries: journalRows/);
});

test("POS reconciliation enforces branch access and remains read-only", () => {
  assert.match(handler, /if \(!await branchAccess\(branchId\)\) return fail\([^;]+403/);
  assert.doesNotMatch(handler, /admin\.rpc\(|\.insert\(|\.update\(|\.delete\(/);
});

const stagingE2E = readFileSync("tests/staging/kds-pos-stock-positive.mjs", "utf8");

test("manual POS staging E2E asserts tender, receipt, Finance, shift and cash reconciliation evidence", () => {
  for (const assertion of [
    /reconciliation\.tender_source, "pos_sale_tenders"/,
    /reconciliation\.tender_matches_sale_total, true/,
    /reconciliation\.receipt\?\.id/,
    /reconciliation\.finance_journal_entries[\s\S]*?status === "posted"/,
    /reconciliation\.shift_snapshot\?\.id, shift\.id/,
    /reconciliation\.cash_reconciliations[\s\S]*?row\.shift_id === shift\.id/,
    /reconciliation\.reconciliation_evidence\?\.immutable_receipt_present, true/,
  ]) assert.match(stagingE2E, assertion);
});

test("manual POS staging E2E verifies hold/list/resume idempotency and immutable receipt replay", () => {
  for (const assertion of [
    /erp-hold-pos-order/,
    /erp-list-held-pos-orders/,
    /erp-resume-pos-order/,
    /heldReplay\.idempotent_replay, true/,
    /resumedReplay\.sale_idempotency_key, resumed\.sale_idempotency_key/,
    /erp-get-pos-receipt/,
    /receiptReplay\.receipt_id, receipt\.receipt_id/,
    /receiptReplay\.snapshot, receipt\.snapshot/,
  ]) assert.match(stagingE2E, assertion);
});


const cashCloseSql = readFileSync("supabase/tests/pos_cash_reconciliation_idempotency_close_gate.test.sql", "utf8");

test("disposable pgTAP suite covers both rejected and successful reconciled shift-close paths", () => {
  assert.match(cashCloseSql, /select plan\\(28\\)/);
  assert.match(cashCloseSql, /pos_cash_reconciliation_required/);
  assert.match(cashCloseSql, /pos_cash_reconciliation_stale/);
  assert.match(cashCloseSql, /valid close baseline/);
  assert.match(cashCloseSql, /valid reconciled close/);
  assert.match(cashCloseSql, /result->'shift'->>'status'[\\s\\S]*?'closed'/);
  assert.match(cashCloseSql, /successful close writes exactly one immutable close snapshot/);
  assert.match(cashCloseSql, /successful close snapshot records the operator counted cash amount/);
});
