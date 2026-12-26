import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");
const paymentPolicy = readFileSync(new URL("../../src/pos-payment-policy.mjs", import.meta.url), "utf8");
const adapter = readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");
const tenantPolicyMigration = readFileSync(new URL("../../supabase/migrations/20261129145201_pos_payment_intent_midtrans_event_atomic.sql", import.meta.url), "utf8");
const manualPaymentMigration = readFileSync(new URL("../../supabase/migrations/20261129145439_pos_reseller_manual_approval_and_tender_atomic.sql", import.meta.url), "utf8");

test("POS cashier checkout is cash-only until provider verification is certified", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /method!=="cash"/);
  assert.match(block, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /POS_IDEMPOTENCY_KEY_REQUIRED/);
  assert.doesNotMatch(block, /crypto\.randomUUID\(\)/);
  assert.doesNotMatch(block, /pos_create_payment_intent_atomic/);
});

test("POS split tender remains fail-closed and cannot create multiple tender allocations", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  const block = edge.slice(start, rpc);
  assert.match(block, /Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(block, /let tenders:any\[\]\|null/);
});

test("offline synchronization remains cash-only and rejects split tender", () => {
  const start = edge.indexOf('if (action === "erp-sync-offline-operation")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /offlineTenders\?\.length/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /method!==["']cash["']/);
});

test("payment policy resolves trusted tenant account type and HQ payment configuration", () => {
  assert.match(paymentPolicy, /ACCOUNT_TYPES.*standard.*reseller/s);
  assert.match(paymentPolicy, /METHODS.*cash.*bank_transfer.*qris/s);
  assert.match(paymentPolicy, /resolveTenantAccountType/);
  assert.match(paymentPolicy, /resolveHqPaymentInstructions/);
  assert.match(tenantPolicyMigration, /POS_MANUAL_PAYMENT_RESELLER_ONLY/);
});

test("manual reseller submissions and decisions remain tenant-scoped and separate-of-duty", () => {
  assert.match(manualPaymentMigration, /POS_MANUAL_PAYMENT_RESELLER_ONLY/);
  assert.match(manualPaymentMigration, /POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED/);
  assert.match(manualPaymentMigration, /pos_manual_payment_submissions_immutable/);
  assert.match(manualPaymentMigration, /pos_manual_payment_decisions_immutable/);
  assert.match(manualPaymentMigration, /POS_MANUAL_PAYMENT_APPROVAL_INVALID/);
  assert.match(manualPaymentMigration, /tenant_id uuid not null/);
});

test("POS UI disables Midtrans, bank transfer, QRIS and split tender", () => {
  assert.match(ui, /value="midtrans" disabled/);
  assert.match(ui, /value="qris" disabled/);
  assert.match(ui, /value="bank_transfer" disabled/);
  assert.match(ui, /id="posUseSplitTender" disabled/);
});

test("POS workflow adapter rejects noncash before invoking checkout RPC", () => {
  assert.match(adapter, /if\(i\.paymentMethod!==["']cash["']\)/);
  assert.match(adapter, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(adapter, /paymentMethod===["']midtrans["']/);
});
