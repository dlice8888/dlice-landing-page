import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const migration = await readFile(new URL("../../supabase/migrations/20261124134101_20261124193500_pos_checkout_lifecycle.sql", import.meta.url), "utf8");

function actionBlock(name, nextAction) {
  const start = edge.indexOf(`if (action === "${name}")`);
  assert.notEqual(start, -1, `missing action ${name}`);
  const end = nextAction ? edge.indexOf(`if (action === "${nextAction}")`, start + 1) : edge.length;
  assert.ok(end > start, `could not delimit action ${name}`);
  return edge.slice(start, end);
}

test("checkout lifecycle migration keeps hold/resume and immutable receipt schema with private RPC access", () => {
  for (const table of ["pos_held_orders", "pos_sale_receipts", "pos_checkout_idempotency_requests"]) {
    assert.match(migration, new RegExp(`CREATE TABLE public\.${table}`));
    assert.match(migration, new RegExp(`ALTER TABLE public\.${table} ENABLE ROW LEVEL SECURITY`));
  }
  for (const rpc of ["erp_hold_pos_order", "erp_resume_pos_order", "erp_get_pos_receipt"]) {
    assert.match(migration, new RegExp(`CREATE OR REPLACE FUNCTION public\.${rpc}`));
    assert.match(migration, new RegExp(`REVOKE ALL ON FUNCTION public\.${rpc}`));
    assert.match(migration, new RegExp(`GRANT EXECUTE ON FUNCTION public\.${rpc}.*service_role`, "i"));
  }
});

test("hold and resume are branch-authorized, actor-scoped and preserve the sale idempotency key", () => {
  const hold = actionBlock("erp-hold-pos-order", "erp-resume-pos-order");
  const resume = actionBlock("erp-resume-pos-order", "erp-get-pos-receipt");
  assert.match(hold, /branchAccess\(branchId\)/);
  assert.match(hold, /erp_hold_pos_order/);
  assert.match(hold, /p_actor_user_id:\s*actor\.user\.id/);
  assert.match(resume, /branchAccess\(branchId\)/);
  assert.match(resume, /erp_resume_pos_order/);
  assert.match(resume, /p_actor_user_id:\s*actor\.user\.id/);
  assert.match(ui, /holdPosOrder/);
  assert.match(ui, /loadHeldPosOrders/);
  assert.match(ui, /posResumeIdempotencyKey/);
});

test("immutable receipt is branch-authorized and read from the database snapshot", () => {
  const receipt = actionBlock("erp-get-pos-receipt", "erp-create-pos-sale");
  assert.match(receipt, /branchAccess\(branchId\)/);
  assert.match(receipt, /erp_get_pos_receipt/);
  assert.match(ui, /printPosReceipt/);
  assert.match(migration, /pos_sale_receipts_sale_key/);
  assert.match(migration, /snapshot jsonb/);
});

test("POS checkout and offline replay fail closed for noncash and split tender", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const checkout = edge.slice(start, rpc);
  assert.match(checkout, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(checkout, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(ui, /id="posUseSplitTender" disabled/);
  const offline = actionBlock("erp-sync-offline-operation", "erp-reconcile-pos-sale");
  assert.match(offline, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(offline, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
});

test("split tender Edge action remains branch-authorized and returns 409 before any tender RPC", () => {
  const block = actionBlock("erp-create-pos-sale-split", "erp-hold-pos-order");
  assert.match(block, /hasPerm\("pos"\)/);
  assert.match(block, /branchAccess\(branchId\)/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(block, /409/);
  assert.doesNotMatch(block, /erp_create_pos_sale_split_tender_idempotent/);
  assert.doesNotMatch(block, /admin\.rpc\(/);
});

test("modifier and held-order discovery remain branch-authorized", () => {
  const modifiers = actionBlock("erp-list-product-modifiers", "erp-save-product-modifier");
  const held = actionBlock("erp-list-held-pos-orders", "erp-hold-pos-order");
  assert.match(modifiers, /hasHQPermission\("production"\)/);
  assert.match(modifiers, /product_modifiers/);
  assert.match(held, /branchAccess\(branchId\)/);
  assert.match(held, /actor_user_id.*actor\.user\.id/);
  assert.match(held, /status.*held/);
});
