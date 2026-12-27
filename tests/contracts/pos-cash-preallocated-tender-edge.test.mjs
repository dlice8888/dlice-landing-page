import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const routeStart = edge.indexOf('if (action === "erp-create-pos-sale")');
const routeEnd = edge.indexOf('if (action === "erp-transition-pos-fulfillment")', routeStart);
const route = edge.slice(routeStart, routeEnd);

test("cash checkout consumes the atomic tender and reads the committed immutable receipt", () => {
  const cashStart = route.indexOf('if(method==="cash"){');
  const cashEnd = route.indexOf("return json({...data", cashStart);
  const cash = route.slice(cashStart, cashEnd);
  assert.ok(cashStart >= 0 && cashEnd > cashStart);
  assert.match(route, /p_tenders:\s*null/);
  assert.match(cash, /from\("pos_sale_tenders"\)/);
  assert.match(cash, /tender_sequence",1/);
  assert.match(cash, /erp_get_pos_receipt/);
  assert.match(cash, /POS_IMMUTABLE_RECEIPT_REQUIRED|POS_IMMUTABLE_RECEIPT/);
  assert.doesNotMatch(cash, /admin\.rpc\("pos_record_tender_atomic"/);
  assert.doesNotMatch(route, /else if\(method==="midtrans"\)/);
});

test("noncash methods fail before sale creation and cannot create a provider intent", () => {
  const rpc = route.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"');
  const beforeRpc = route.slice(0, rpc);
  assert.match(beforeRpc, /method!=="cash"/);
  assert.match(beforeRpc, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.doesNotMatch(route, /pos_create_payment_intent_atomic/);
});
