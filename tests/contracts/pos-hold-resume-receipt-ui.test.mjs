import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const html=readFileSync("erp.html","utf8");
const edge=readFileSync("supabase/functions/dlice-orders/index.ts","utf8");
test("POS UI exposes branch-scoped hold listing and resume controls",()=>{
 assert.match(html,/id="holdPosOrder"/);assert.match(html,/id="refreshHeldPosOrders"/);
 for(const action of ["erp-list-held-pos-orders","erp-hold-pos-order","erp-resume-pos-order"])assert.match(html,new RegExp(action));
 assert.match(html,/posResumeIdempotencyKey=resumed\.sale_idempotency_key/);
 assert.match(html,/operationKey=posResumeIdempotencyKey\|\|crypto\.randomUUID\(\)/);
});
test("Hold persists a cart snapshot only and does not create a sale or tender",()=>{
 const start=html.indexOf("$('holdPosOrder').onclick"),end=html.indexOf("$('refreshHeldPosOrders').onclick",start);
 assert.ok(start>=0&&end>start);const block=html.slice(start,end);
 assert.match(block,/items,payment_method:/);assert.match(block,/fulfillment/);
 assert.doesNotMatch(block,/erp-create-pos-sale|pos_record_tender|payment_status/);
});
test("Only paid POS sales expose print action backed by immutable receipt RPC",()=>{
 assert.match(html,/s\.payment_status==='paid'/);assert.match(html,/data-pos-receipt=/);
 assert.match(html,/erp-get-pos-receipt/);assert.match(html,/d\.snapshot\|\|d\.receipt\?\.snapshot/);
});
test("Edge hold/resume/receipt endpoints retain permission and branch checks",()=>{
 for(const action of ["erp-list-held-pos-orders","erp-hold-pos-order","erp-resume-pos-order","erp-get-pos-receipt"]){
  const start=edge.indexOf('if (action === "'+action+'")'),end=edge.indexOf("\n  if (action ===",start+10);
  assert.ok(start>=0&&end>start,action+" missing");
  const block=edge.slice(start,end);assert.match(block,/branchAccess\(branchId\)/);
  assert.match(block,/hasPerm\("pos"\)/);
 }
});
