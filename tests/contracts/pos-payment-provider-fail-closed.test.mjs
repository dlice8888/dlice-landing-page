import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");
const migration = readFileSync(new URL("../../supabase/migrations/20261128104000_pos_sale_fulfillment_types.sql", import.meta.url), "utf8");
const adapter = readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");

test("POS admin checkout rejects split tender before the database RPC", () => {
  const start=edge.indexOf('if (action === "erp-create-pos-sale")'),rpc=edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"',start);
  assert.ok(start>=0&&rpc>start);const block=edge.slice(start,rpc);
  assert.match(block,/Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block,/POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
});

test("POS checkout resolves only active global HQ bank transfer and QRIS settings",()=>{
 const start=edge.indexOf('if (action === "erp-create-pos-sale")'),rpc=edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"',start);
 const block=edge.slice(start,rpc);
 assert.match(block,/\["cash","bank_transfer","qris"\]\.includes\(method\)/);
 assert.match(block,/admin\.from\("payment_settings"\)/);
 assert.match(block,/settingsMethod=method==="qris"\?"dlice_qris":"bank_transfer"/);
 assert.match(block,/source:"hq"/);
 assert.match(edge,/payment_instructions:paymentInstructions/);
});

test("offline POS synchronization remains cash-only and rejects split tender",()=>{
 const start=edge.indexOf('if (action === "erp-sync-offline-operation")'),rpc=edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"',start);
 assert.ok(start>=0&&rpc>start);const block=edge.slice(start,rpc);
 assert.match(block,/offlineTenders\?\.length/);
 assert.match(block,/POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
 assert.match(block,/method!=="cash"/);
 assert.match(block,/POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
});

test("manual proof upload and HQ decision actions use atomic database RPCs",()=>{
 assert.match(edge,/erp-submit-pos-manual-payment/);
 assert.match(edge,/pos_submit_manual_payment_atomic/);
 assert.match(edge,/dlice-payment-proofs/);
 assert.match(edge,/erp-list-pos-manual-payments/);
 assert.match(edge,/erp-decide-pos-manual-payment/);
 assert.match(edge,/pos_decide_manual_payment_atomic/);
 assert.match(edge,/submission\.submitted_by===actor\.user\.id/);
});

test("database migration keeps manual tender behind recorded approval and separation of duties",()=>{
 assert.match(migration,/POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
 assert.match(migration,/POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
 assert.doesNotMatch(migration,/erp_create_pos_sale_split_tender_idempotent\(/);
});

test("POS UI enables only HQ manual noncash methods and exposes proof/review workflow",()=>{
 assert.match(ui,/value="qris">QRIS D’Lice/);
 assert.match(ui,/value="bank_transfer">Transfer bank D’Lice HQ/);
 assert.match(ui,/value="card" disabled/);
 assert.match(ui,/id="posUseSplitTender" disabled/);
 assert.match(ui,/id="posManualProofFile"/);
 assert.match(ui,/id="submitPosManualProof"/);
 assert.match(ui,/id="posManualReviewPanel"/);
 assert.match(ui,/erp-submit-pos-manual-payment/);
 assert.match(ui,/erp-list-pos-manual-payments/);
});

test("POS adapters allow only manual methods after trusted HQ resolver and fail closed on missing configuration",()=>{
 const cartStart=adapter.indexOf("checkoutPosCartAtomically"),cartEnd=adapter.indexOf("createPosOrderAtomically",cartStart),cart=adapter.slice(cartStart,cartEnd);
 assert.match(cart,/resolveManualPolicy\(tenantId,i\.paymentMethod\)/);
 assert.match(cart,/POS_PAYMENT_METHOD_DISABLED/);
 assert.match(cart,/manualPaymentInstructions/);
 const orderStart=adapter.indexOf("createPosOrderAtomically"),orderEnd=adapter.indexOf("createPaymentIntentAtomically",orderStart),order=adapter.slice(orderStart,orderEnd);
 assert.match(order,/resolveManualPolicy\(tenantId,i\.paymentMethod\)/);
 assert.match(order,/POS_PAYMENT_METHOD_DISABLED/);
});
