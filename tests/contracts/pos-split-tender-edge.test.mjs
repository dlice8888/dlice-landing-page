import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("POS checkout rejects split tender before the atomic checkout RPC", () => {
  const start = edge.indexOf('if (action === "erp-create-pos-sale")');
  const rpc = edge.indexOf('admin.rpc("pos_create_order_with_fulfillment_atomic"', start);
  assert.ok(start >= 0 && rpc > start, "canonical checkout handler and RPC must exist");
  const block = edge.slice(start, rpc);
  assert.match(block, /Array\.isArray\(body\.tenders\)&&body\.tenders\.length>0/);
  assert.match(block, /POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(ui, /id="posUseSplitTender" disabled/);
});

test("no standalone split-tender Edge route can bypass provider verification", () => {
  assert.doesNotMatch(edge, /if\s*\(action\s*===\s*"erp-create-pos-sale-split"\)/);
});
