#!/usr/bin/env node
/**
 * Staging-only submission of seven historical cash repair requests to the
 * existing Finance approval inbox. This script never writes tenders, receipts,
 * Finance journals, or reconciliation snapshots.
 */
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { serviceRoleHeaders } from "../runtime/supabase-api-key.mjs";

const PROJECT_URL = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const TENANT_ID = "00000000-0000-4000-8000-000000000001";
const BRANCH_ID = "90000000-0000-4000-8000-000000000001";
const CASHIER_ID = "378f02bc-2719-4b07-9107-4ce94299aa27";
const APPROVAL_REFERENCE = (process.env.FINANCE_CONTROLLER_APPROVAL_REFERENCE || "").trim();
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
assert.match(APPROVAL_REFERENCE, /^[A-Za-z0-9][A-Za-z0-9._:/-]{5,119}$/,
  "Finance Controller approval reference is required");

const headers = { ...serviceRoleHeaders(key), accept: "application/json" };

async function rows(table, filters, select = "*") {
  const url = new URL(base + "/rest/v1/" + table);
  url.searchParams.set("select", select);
  for (const [name, value] of Object.entries(filters)) url.searchParams.set(name, value);
  const response = await fetch(url, { headers });
  if (!response.ok) throw new Error("Read " + table + " failed: HTTP " + response.status);
  const value = await response.json();
  assert.ok(Array.isArray(value), "Expected array response from " + table);
  return value;
}

async function rpc(name, payload) {
  const response = await fetch(base + "/rest/v1/rpc/" + name, {
    method: "POST",
    headers: { ...headers, "content-type": "application/json" },
    body: JSON.stringify(payload),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    const detail = typeof body.message === "string" ? body.message : "no error detail";
    throw new Error(name + " failed HTTP " + response.status + ": " + detail);
  }
  return body;
}

const branchRows = await rows("branches", {
  id: "eq." + BRANCH_ID,
  tenant_id: "eq." + TENANT_ID,
}, "id,tenant_id,code,status");
assert.equal(branchRows.length, 1, "QA-DLICE-A branch mapping must exist exactly once");
assert.equal(branchRows[0].code, "QA-DLICE-A");
assert.equal(branchRows[0].status, "active");

const sales = await rows("pos_sales", {
  id: "in.(" + TARGETS.map(x => x.id).join(",") + ")",
}, "id,transaction_code,branch_id,shift_id,cashier_user_id,total_idr,payment_method,payment_status,business_date");
assert.equal(sales.length, TARGETS.length, "All seven reviewed historical sales must exist");
const byId = new Map(sales.map(s => [s.id, s]));
const evidence = {
  status: "running",
  project: "dlice-staging",
  tenant_id: TENANT_ID,
  branch_id: BRANCH_ID,
  created_by: CASHIER_ID,
  approval_reference: APPROVAL_REFERENCE,
  requests: [],
};

for (const target of TARGETS) {
  const sale = byId.get(target.id);
  assert.ok(sale, "Missing historical sale " + target.id);
  assert.equal(sale.transaction_code, target.code, "Sale ID/code pairing changed");
  assert.equal(sale.branch_id, BRANCH_ID);
  assert.equal(sale.cashier_user_id, CASHIER_ID);
  assert.equal(sale.payment_method, "cash");
  assert.equal(sale.payment_status, "paid");
  assert.equal(Number(sale.total_idr), 100);
  assert.ok(sale.business_date);

  const [shifts, items, kds, stock, tenders, receipts, journals, idempotency] = await Promise.all([
    rows("pos_shifts", { id: "eq." + sale.shift_id, branch_id: "eq." + BRANCH_ID },
      "id,status,expected_cash_idr,counted_cash_idr,cash_variance_idr"),
    rows("pos_sale_items", { sale_id: "eq." + sale.id }, "id"),
    rows("kitchen_tickets", { pos_sale_id: "eq." + sale.id }, "id"),
    rows("stock_movements", { reference_id: "eq." + sale.id }, "id"),
    rows("pos_sale_tenders", { sale_id: "eq." + sale.id }, "id"),
    rows("pos_sale_receipts", { sale_id: "eq." + sale.id }, "id"),
    rows("finance_journal_entries", { source_id: "eq." + sale.id }, "id"),
    rows("pos_tender_idempotency_requests", { sale_id: "eq." + sale.id }, "id"),
  ]);
  assert.equal(shifts.length, 1);
  assert.equal(shifts[0].status, "closed");
  assert.equal(Number(shifts[0].expected_cash_idr), 100);
  assert.equal(Number(shifts[0].counted_cash_idr), 100);
  assert.equal(Number(shifts[0].cash_variance_idr), 0);
  assert.equal(items.length, 1);
  assert.equal(kds.length, 1);
  assert.equal(stock.length, 2);
  assert.equal(tenders.length, 0, "No tender may exist before Finance approval");
  assert.equal(receipts.length, 0, "No receipt may exist before Finance approval");
  assert.equal(journals.length, 0, "No Finance journal may exist before Finance approval");
  assert.equal(idempotency.length, 0, "No tender idempotency row may exist before Finance approval");

  const approvalId = await rpc("enqueue_executive_approval", {
    p_tenant_id: TENANT_ID,
    p_category: "finance",
    p_entity_type: "historical_cash_tender_backfill",
    p_entity_id: sale.id,
    p_branch_id: BRANCH_ID,
    p_created_by: CASHIER_ID,
    p_amount_idr: Number(sale.total_idr),
    p_reason: APPROVAL_REFERENCE,
  });
  assert.match(String(approvalId), /^[0-9a-f-]{36}$/i, "Approval request UUID is required");

  const approvalRows = await rows("executive_approval_requests", {
    id: "eq." + approvalId,
    tenant_id: "eq." + TENANT_ID,
    entity_type: "eq.historical_cash_tender_backfill",
    entity_id: "eq." + sale.id,
    branch_id: "eq." + BRANCH_ID,
  }, "id,status,category,entity_type,entity_id,branch_id,created_by,amount_idr,reason,required_roles,allow_self_approval,source_version,version");
  assert.equal(approvalRows.length, 1, "Exactly one Finance approval request must exist");
  const approval = approvalRows[0];
  assert.ok(["pending", "claimed", "approved"].includes(approval.status),
    "Approval request must remain available to the Finance approval workflow");
  assert.equal(approval.category, "finance");
  assert.equal(approval.created_by, CASHIER_ID);
  assert.equal(Number(approval.amount_idr), Number(sale.total_idr));
  assert.equal(approval.reason, APPROVAL_REFERENCE);
  assert.ok(Array.isArray(approval.required_roles) && approval.required_roles.includes("finance_controller"));
  assert.equal(approval.allow_self_approval, false);

  evidence.requests.push({
    sale_id: sale.id,
    transaction_code: sale.transaction_code,
    amount_idr: Number(sale.total_idr),
    approval_id: approval.id,
    status: approval.status,
    source_version: approval.source_version,
    version: approval.version,
  });
  console.log("PASS Finance approval request " + sale.transaction_code + ": " + approval.status);
}

assert.equal(evidence.requests.length, 7);
assert.equal(evidence.requests.reduce((sum, row) => sum + row.amount_idr, 0), 700);
evidence.status = "SUBMITTED_FOR_INDEPENDENT_FINANCE_APPROVAL";
evidence.completed_at = new Date().toISOString();
await mkdir("artifacts", { recursive: true });
await writeFile("artifacts/historical-cash-finance-approval-request-evidence.json",
  JSON.stringify(evidence, null, 2));
console.log("PASS: seven Finance approval requests are available in the existing approval inbox. No tender, receipt, Finance journal, or cash reconciliation was written.");
