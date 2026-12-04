#!/usr/bin/env node
/**
 * Guarded entry point for the seven reviewed historical Cash repairs.
 * The preflight-only mode is read-only. Mutation starts only after all seven
 * original-date fiscal periods are uniquely OPEN and Finance authorization is explicit.
 */
import assert from "node:assert/strict";
import { serviceRoleHeaders, isServiceRoleKey } from "../runtime/supabase-api-key.mjs";

const PROJECT_URL = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const TENANT_ID = "00000000-0000-4000-8000-000000000001";
const BRANCH_ID = "90000000-0000-4000-8000-000000000001";
const CASHIER_ID = "378f02bc-2719-4b07-9107-4ce94299aa27";
const REFERENCE = "historical-cash-tender-backfill-2026-12-04";
const TARGETS = [
  ["a563f13d-5bfc-4c8a-b5c9-5854e491f2c8", "POS-QA-DLICE-A-20261025-B0F49B"],
  ["289613a8-29e2-4545-aefb-c5b70e229609", "POS-QA-DLICE-A-20261025-63E532"],
  ["10772b2d-c6c0-44f8-b2fe-2e9417a16dbe", "POS-QA-DLICE-A-20261025-5F8048"],
  ["9c9c35b1-7455-4f01-ba5c-67855d53d0bf", "POS-QA-DLICE-A-20261025-DB24A7"],
  ["8b0a6dd0-ba2c-4889-a951-95340e31afdf", "POS-QA-DLICE-A-20261025-B59E6F"],
  ["ba4f1628-b8a2-4652-8748-ab89926f8cbb", "POS-QA-DLICE-A-20261027-5DF7A0"],
  ["cbce8b2d-623b-45c8-9754-108903a02df9", "POS-QA-DLICE-A-20261129-6B9780"],
];

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/$/, "");
const key = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
assert.equal(base, PROJECT_URL, "Refusing to run outside the exact D'Lice staging project");
assert.equal(process.env.CONFIRM_STAGING_MUTATIONS, "true", "Explicit staging mutation confirmation is required");
assert.equal(process.env.FINANCE_PERIODS_AUTHORIZED, "true", "Finance Controller authorization is required");
assert.ok(isServiceRoleKey(key), "A valid staging service-role key from the protected Environment is required");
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

async function rpcProbe() {
  const response = await fetch(`${base}/rest/v1/rpc/pos_reconcile_historical_cash_shift_atomic`, {
    method: "POST",
    headers: { ...headers, "content-type": "application/json" },
    body: JSON.stringify({
      p_shift_id: "00000000-0000-4000-8000-000000000000",
      p_reference: REFERENCE,
    }),
  });
  const body = await response.json().catch(() => ({}));
  assert.equal(response.status, 404, "Snapshot RPC must reject the deliberately unknown shift without mutation");
  assert.equal(body.message, "POS_HISTORICAL_SHIFT_NOT_IN_APPROVED_REPAIR_SET",
    "Snapshot RPC is missing, inaccessible, or not the reviewed allowlisted implementation");
}

async function preflight() {
  const branch = await rows("branches", {
    id: `eq.${BRANCH_ID}`,
    tenant_id: `eq.${TENANT_ID}`,
  }, "id,tenant_id,code,status");
  assert.equal(branch.length, 1);
  assert.equal(branch[0].code, "QA-DLICE-A");
  assert.equal(branch[0].status, "active");

  const sales = await rows("pos_sales", {
    id: `in.(${TARGETS.map(([id]) => id).join(",")})`,
  }, "id,transaction_code,branch_id,shift_id,cashier_user_id,total_idr,payment_method,payment_status,business_date");
  assert.equal(sales.length, TARGETS.length, "All seven reviewed sales must exist before any write");
  const byId = new Map(sales.map(sale => [sale.id, sale]));
  const periodEvidence = [];

  for (const [id, code] of TARGETS) {
    const sale = byId.get(id);
    assert.ok(sale, `Missing allowlisted sale ${id}`);
    assert.equal(sale.transaction_code, code, "Sale ID/code pairing changed");
    assert.equal(sale.branch_id, BRANCH_ID);
    assert.equal(sale.cashier_user_id, CASHIER_ID);
    assert.equal(sale.payment_method, "cash");
    assert.equal(sale.payment_status, "paid");
    assert.equal(Number(sale.total_idr), 100);
    assert.ok(sale.business_date);

    const periods = await rows("fiscal_periods", {
      starts_on: `lte.${sale.business_date}`,
      ends_on: `gte.${sale.business_date}`,
    }, "id,period_code,starts_on,ends_on,status");
    assert.equal(periods.length, 1,
      `Accounting HOLD: expected exactly one fiscal period covering original business date ${sale.business_date}; found ${periods.length}`);
    assert.equal(periods[0].status, "open",
      `Accounting HOLD: fiscal period ${periods[0].period_code} is not OPEN`);
    periodEvidence.push({
      business_date: sale.business_date,
      fiscal_period_id: periods[0].id,
      period_code: periods[0].period_code,
      status: periods[0].status,
    });
  }

  await rpcProbe();
  return { sales: sales.length, periodEvidence };
}

const result = await preflight();
console.log(`PASS read-only preflight: ${result.sales} allowlisted sales; ${result.periodEvidence.length} unique OPEN original-date fiscal periods; snapshot RPC available.`);
if (process.argv.includes("--preflight-only")) process.exit(0);

await import("./historical-cash-tender-backfill.mjs");
