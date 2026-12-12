import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");
const paymentPolicy = readFileSync(new URL("../../src/pos-payment-policy.mjs", import.meta.url), "utf8");
const adapter = readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");
const tenantPolicyMigration = readFileSync(new URL("../../supabase/migrations/20261129145201_pos_payment_intent_midtrans_event_atomic.sql", import.meta.url), "utf8");
const manualPaymentMigration = readFileSync(new URL("../../supabase/migrations/20261129145439_pos_reseller_manual_approval_and_tender_atomic.sql", import.meta.url), "utf8");

test("POS checkout keeps split tender disabled until aggregate allocation workflow is implemented", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const block = edge.slice(start, rpc);
  assert.match(block, /Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
});

test("POS checkout routes cash, Midtrans and Reseller manual methods to the atomic database gate", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  const block = edge.slice(start, rpc);
  assert.match(block, /\["cash","midtrans","bank_transfer","qris"\]/);
  assert.doesNotMatch(block, /method!==["']cash["']/);
  assert.match(tenantPolicyMigration, /POS_MANUAL_PAYMENT_RESELLER_ONLY/);
  assert.match(tenantPolicyMigration, /p_payment_method not in \('cash','midtrans','bank_transfer','qris'\)/);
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

test("payment policy resolves trusted account type and limits manual transfer/QRIS to Reseller", () => {
  assert.match(paymentPolicy, /POS_ACCOUNT_TYPES.*standard.*reseller/s);
  assert.match(paymentPolicy, /POS_PAYMENT_METHODS.*cash.*midtrans.*bank_transfer.*qris/s);
  assert.match(paymentPolicy, /paymentMethod\) && accountType !== ["']reseller["']/);
  assert.match(tenantPolicyMigration, /account_type/);
  assert.match(tenantPolicyMigration, /POS_MANUAL_PAYMENT_RESELLER_ONLY/);
});

test("Midtrans payment intent and provider events are server-verified and tenant-scoped", () => {
  assert.match(tenantPolicyMigration, /p_payment_method<>'midtrans' or p_provider_id<>'midtrans'/);
  assert.match(tenantPolicyMigration, /p_signature_verified is distinct from true/);
  assert.match(tenantPolicyMigration, /POS_PROVIDER_AMOUNT_MISMATCH/);
  assert.match(tenantPolicyMigration, /POS_PROVIDER_EVENT_TENANT_SCOPE_DENIED/);
});

test("manual Reseller submissions and decisions are immutable, tenant-scoped and separate-of-duty", () => {
  assert.match(manualPaymentMigration, /POS_MANUAL_PAYMENT_RESELLER_ONLY/);
  assert.match(manualPaymentMigration, /POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED/);
  assert.match(manualPaymentMigration, /pos_manual_payment_submissions_immutable/);
  assert.match(manualPaymentMigration, /pos_manual_payment_decisions_immutable/);
  assert.match(manualPaymentMigration, /POS_MANUAL_PAYMENT_APPROVAL_INVALID/);
  assert.match(manualPaymentMigration, /tenant_id uuid not null/);
});

test("POS UI exposes Midtrans and keeps split tender disabled; Reseller methods await HQ setup", () => {
  assert.match(ui, /id="posPayment"[^>]*>.*?value="midtrans"/s);
  assert.match(ui, /value="qris" disabled/);
  assert.match(ui, /value="bank_transfer" disabled/);
  assert.match(ui, /id="posUseSplitTender" disabled/);
});

test("POS workflow adapter resolves account policy before allowing each payment method", () => {
  assert.match(adapter, /resolvePosPaymentPolicy/);
  assert.match(adapter, /pos_resolve_tenant_account_type/);
  assert.match(adapter, /bank_transfer/);
  assert.match(adapter, /qris/);
  assert.match(adapter, /paymentMethod==="midtrans"/);
  assert.match(adapter, /pos_create_payment_intent_atomic/);
});
