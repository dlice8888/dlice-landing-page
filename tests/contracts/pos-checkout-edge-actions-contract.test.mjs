import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");

function action(name, nextName) {
  const start = edge.indexOf(`if (action === "${name}")`);
  assert.notEqual(start, -1, `${name} route exists`);
  const nextPattern = nextName
    ? new RegExp(`\\\\s*if \\\\(action === "${nextName}"\\\\)`)
    : /\\n\\s*if \\(action ===/;
  const match = nextPattern.exec(edge.slice(start + 1));
  assert.ok(match, `${name} route has a following boundary`);
  return edge.slice(start, start + 1 + match.index);
}

test("POS hold/resume/receipt routes are permission-mapped; standalone split route stays absent", () => {
  for (const name of [
    "erp-list-held-pos-orders",
    "erp-hold-pos-order",
    "erp-resume-pos-order",
    "erp-get-pos-receipt",
  ]) assert.match(edge, new RegExp(`"${name}": "pos"`));
  assert.doesNotMatch(edge, /"erp-create-pos-sale-split": "pos"/);
  assert.doesNotMatch(edge, /if\\s*\\(action\\s*===\\s*"erp-create-pos-sale-split"\\)/);
});

test("held-order listing is branch and actor scoped", () => {
  const route = action("erp-list-held-pos-orders", "erp-hold-pos-order");
  assert.match(route, /hasPerm\\("pos"\\)/);
  assert.match(route, /branchAccess\\(branchId\\)/);
  assert.match(route, /eq\\("branch_id", branchId\\).*eq\\("actor_user_id", actor\\.user\\.id\\)/s);
});

test("split tender fails closed through canonical checkout and has no alternate RPC route", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start);
  const checkout = edge.slice(start, rpc);
  assert.match(checkout, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(checkout, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(edge, /erp_create_pos_sale_split_tender_idempotent/);
});

test("hold and resume are authenticated, branch-scoped, actor-attributed RPCs", () => {
  const hold = action("erp-hold-pos-order", "erp-resume-pos-order");
  const resume = action("erp-resume-pos-order", "erp-get-pos-receipt");
  for (const route of [hold, resume]) {
    assert.match(route, /hasPerm\\("pos"\\)/);
    assert.match(route, /branchAccess\\(branchId\\)/);
    assert.match(route, /p_actor_user_id: actor\\.user\\.id/);
  }
  assert.match(hold, /erp_hold_pos_order/);
  assert.match(resume, /erp_resume_pos_order/);
});

test("receipt retrieval is permission and branch scoped", () => {
  const route = action("erp-get-pos-receipt", "erp-create-pos-sale");
  assert.match(route, /hasPerm\\("pos"\\).*hasPerm\\("reports"\\)/s);
  assert.match(route, /branchAccess\\(branchId\\)/);
  assert.match(route, /erp_get_pos_receipt/);
  assert.match(route, /p_actor_user_id: actor\\.user\\.id/);
});
