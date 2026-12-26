import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const adapter = await readFile(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");

test("POS cashier checkout rejects every noncash method before the atomic sale RPC", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /method!=="cash"/);
  assert.match(block, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /POS_IDEMPOTENCY_KEY_REQUIRED/);
  assert.doesNotMatch(block, /crypto\.randomUUID\(\)/);
  assert.doesNotMatch(block, /pos_create_payment_intent_atomic/);
  assert.match(edge, /p_tenders:\s*null/);
  assert.match(adapter, /i\.paymentMethod!=="cash"/);
  assert.match(adapter, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
});

test("POS cashier checkout rejects split tender and has no live tender parser", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  const block = edge.slice(start, rpc);
  assert.match(block, /Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(block, /let tenders:any\[\]\|null/);
});

test("POS UI cannot re-enable Midtrans, QRIS, bank transfer, or split tender", () => {
  assert.match(ui, /value="midtrans" disabled/);
  assert.match(ui, /value="qris" disabled/);
  assert.match(ui, /value="bank_transfer" disabled/);
  assert.match(ui, /id="posUseSplitTender" disabled/);
  assert.doesNotMatch(ui, /option\.disabled=false/);
  assert.ok(ui.includes("$('posPayment').value='cash'"));
});

test("offline POS sync remains cash-only", () => {
  const start = edge.indexOf('if (action === "erp-sync-offline-operation")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /offlineTenders\?\.length/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /method!==["']cash["']/);
});
