import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");
const adapter = readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");

test("POS API rejects split tender before atomic checkout", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  const block = edge.slice(start, rpc);
  assert.match(block, /Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(block, /let tenders:any\[\]\|null/);
  assert.match(edge, /p_tenders:\s*null/);
});

test("POS UI split tender control is disabled and never re-enabled", () => {
  assert.match(ui, /id="posUseSplitTender" disabled/);
  assert.doesNotMatch(ui, /posUseSplitTender[^\n]*disabled=false/);
});

test("workflow adapter rejects noncash and does not construct split tender payloads", () => {
  assert.match(adapter, /if\(i\.paymentMethod!==["']cash["']\)/);
  assert.match(adapter, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(adapter, /tenders:\s*\[/);
  assert.match(adapter, /p_tenders:null/);
  const cartStart = adapter.indexOf("checkoutPosCartAtomically:async i=>{");
  const orderStart = adapter.indexOf("createPosOrderAtomically:async i=>{");
  const checkoutMethods = adapter.slice(cartStart, adapter.indexOf("createMidtransSnapTransaction:", orderStart));
  assert.match(checkoutMethods, /i\.paymentMethod!=="cash"/);
  assert.match(checkoutMethods, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
});

test("offline POS synchronization rejects multiple tender allocations", () => {
  const start = edge.indexOf('if (action === "erp-sync-offline-operation")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  const block = edge.slice(start, rpc);
  assert.match(block, /offlineTenders\?\.length/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
});
