import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);

const start = edge.indexOf('if (action === "erp-create-pos-sale")');
const end = edge.indexOf('if (action === "erp-list-kitchen-tickets")', start);
assert.ok(start >= 0 && end > start, "POS create-sale action must exist");
const route = edge.slice(start, end);
const cashStart = route.indexOf('if(method==="cash"){');
const cashEnd = route.indexOf('}else if(method==="midtrans"){', cashStart);
assert.ok(cashStart >= 0 && cashEnd > cashStart, "cash finalization response path must exist");
const cash = route.slice(cashStart, cashEnd);

test("atomic order RPC is the sole cash tender writer", () => {
  assert.match(route, /admin\.rpc\("pos_create_order_with_fulfillment_atomic"/);
  assert.doesNotMatch(cash, /admin\.rpc\("pos_record_tender_atomic"/);
  assert.match(cash, /admin\.from\("pos_sale_tenders"\)/);
  assert.match(cash, /\.eq\("tender_sequence",1\)\.maybeSingle\(\)/);
});

test("Edge Function validates the preallocated cash tender before returning success", () => {
  assert.match(cash, /Number\(tenderRow\.amount_idr\)!==Number\(data\.total_idr\)/);
  assert.match(cash, /tenderId:tenderRow\.id/);
  assert.match(cash, /remainingIdr:0/);
});

test("immutable receipt is read only after atomic cash finalization", () => {
  assert.match(cash, /admin\.rpc\("erp_get_pos_receipt"/);
  assert.match(cash, /POS_IMMUTABLE_RECEIPT_REQUIRED/);
});
