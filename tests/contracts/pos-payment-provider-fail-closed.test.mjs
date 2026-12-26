import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");
const migration = readFileSync(new URL("../../supabase/migrations/20261129104914_20261128104000_pos_sale_fulfillment_types.sql", import.meta.url), "utf8");
const adapter = readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");

test("POS admin checkout rejects split tender before the database RPC", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
});

test("POS admin checkout accepts cash only until provider verification is certified", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  const block = edge.slice(start, rpc);
  assert.match(block, /method!=="cash"/);
  assert.match(block, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /POS_IDEMPOTENCY_KEY_REQUIRED/);
  assert.doesNotMatch(block, /crypto\.randomUUID\(\)/);
});

test("offline POS synchronization rejects noncash and split tender", () => {
  const start = edge.indexOf('if (action === "erp-sync-offline-operation")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /offlineTenders\?\.length/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /method!=="cash"/);
  assert.match(block, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
});

test("database RPC fails closed for unverified noncash and split tender", () => {
  assert.match(migration, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(migration, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(migration, /erp_create_pos_sale_split_tender_idempotent\(/);
});

test("POS UI disables noncash options and split tender until provider verification is implemented", () => {
  assert.match(ui, /id="posPayment"[^>]*>.*?value="midtrans" disabled/s);
  assert.match(ui, /id="posPayment"[^>]*>.*?value="qris" disabled/s);
  assert.match(ui, /id="posPayment"[^>]*>.*?value="bank_transfer" disabled/s);
  assert.match(ui, /id="posUseSplitTender" disabled/);
  assert.match(ui, /id="posTender1Method"[^>]*>.*?value="qris" disabled/s);
  assert.match(ui, /id="posTender2Method"[^>]*>.*?value="card" disabled/s);
});

test("POS browser adapter resolves tenant account type only through the scoped membership RPC", () => {
  assert.match(adapter, /db\.rpc\("pos_resolve_tenant_account_type",\{p_tenant_id:/);
  assert.doesNotMatch(adapter, /db\.from\("tenants"\)\.select\("account_type"\)/);
});

test("POS adapters fail closed before calling an unavailable split or noncash RPC", () => {
  const cartStart = adapter.indexOf("checkoutPosCartAtomically");
  const cartEnd = adapter.indexOf("createPosOrderAtomically", cartStart);
  const cartBlock = adapter.slice(cartStart, cartEnd);
  assert.match(cartBlock, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(cartBlock, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(cartBlock, /erp_create_pos_sale_split_tender_idempotent/);
  const orderStart = adapter.indexOf("createPosOrderAtomically");
  const orderEnd = adapter.indexOf("createPaymentIntentAtomically", orderStart);
  const orderBlock = adapter.slice(orderStart, orderEnd);
  assert.match(orderBlock, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(orderBlock, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
});
