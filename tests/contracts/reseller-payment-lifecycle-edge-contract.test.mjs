import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("reseller payment API scopes submissions to active reseller branch and finalized approved order", () => {
  assert.match(edge, /erp-submit-reseller-order-payment/);
  assert.match(edge, /erp-list-reseller-order-payments/);
  assert.match(edge, /reseller_tenant_id",branch\.tenant_id/);
  assert.match(edge, /reseller_branch_id",branchId/);
  assert.match(edge, /order\.pricing_state!=="finalized"/);
  assert.match(edge, /amount!==Number\(order\.total_idr\)/);
  assert.match(edge, /proofPath\.startsWith\(orderId\+"\/"\)/);
  assert.match(edge, /idempotency_key:key/);
});

test("Finance payment decisions and settlement reconciliation use protected database RPCs", () => {
  assert.match(edge, /erp-decide-reseller-order-payment/);
  assert.match(edge, /reseller_decide_order_payment_atomic/);
  assert.match(edge, /erp-create-reseller-settlement/);
  assert.match(edge, /erp-list-reseller-finance-account-mappings/);
  assert.match(edge, /erp-save-reseller-finance-account-mapping/);
  assert.match(edge, /isPlatformOwner/);
  assert.match(edge, /erp-match-settlement/);
  assert.match(edge, /reseller_reconcile_settlement_atomic/);
  assert.match(edge, /hasFinanceHQ\(\)/);
});

test("reseller settlement cannot mix standard payment, POS sale and reseller payment sources", () => {
  assert.match(edge, /hasResellerPayments/);
  assert.match(edge, /Number\(hasPos\)\+Number\(hasPaymentRecords\)\+Number\(hasResellerPayments\)!==1/);
});

test("reseller settlement requires provider evidence reference and received net amount", () => {
  assert.match(edge, /providerReference\.length<4/);
  assert.match(edge, /received!==gross-fee/);
  assert.match(edge, /notes\.length<8/);
});
