import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

const sql=readFileSync(new URL("../../supabase/migrations/20261129104914_20261128104000_pos_sale_fulfillment_types.sql",import.meta.url),"utf8");
const receiptSql=readFileSync(new URL("../../supabase/migrations/20261129180000_pos_atomic_receipt_persistence.sql",import.meta.url),"utf8");
const edge=readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const ui=readFileSync(new URL("../../erp.html",import.meta.url),"utf8");
const adapter=readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs",import.meta.url),"utf8");

test("POS fulfillment persists all four order types with type-specific required details",()=>{
 assert.match(sql,/order_type in \('dine_in','takeaway','pickup','delivery'\)/i);
 assert.match(sql,/POS_ORDER_TYPE_DETAILS_INVALID/i);
 assert.match(sql,/table_code text/i);
 assert.match(sql,/pickup_at timestamptz/i);
 assert.match(sql,/delivery_address text/i);
 assert.match(sql,/delivery_area_id text/i);
});
test("POS order and fulfillment creation is one service-role atomic RPC",()=>{
 assert.match(sql,/pos_create_order_with_fulfillment_atomic/i);
 assert.match(sql,/erp_create_pos_sale_idempotent/i);
 assert.match(sql,/POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/i);
 assert.match(sql,/POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED/i);
 assert.doesNotMatch(sql,/erp_create_pos_sale_split_tender_idempotent\(/i);
 assert.match(sql,/pg_advisory_xact_lock/i);
 assert.match(sql,/POS_FULFILLMENT_IDEMPOTENCY_PAYLOAD_MISMATCH/i);
 assert.match(sql,/grant execute on function public\.pos_create_order_with_fulfillment_atomic[\s\S]*?to service_role/i);
});
test("pickup time uses branch timezone and delivery data is mandatory",()=>{
 assert.match(sql,/at time zone v_branch\.timezone/i);
 assert.match(sql,/v_type='delivery' and \(v_delivery_address is null or v_delivery_area_id is null\)/i);
 assert.match(sql,/POS_PICKUP_TIME_IN_PAST/i);
});
test("Edge, adapter and POS UI use the fulfillment workflow",()=>{
 assert.match(edge,/admin\.rpc\("pos_create_order_with_fulfillment_atomic"/i);
 assert.match(edge,/pos_sale_fulfillments\(order_type,table_code,pickup_at,delivery_address,delivery_area_id,order_status,fulfillment_status,version\)/i);
 assert.match(adapter,/createPosOrderAtomically:async/i);
 for(const id of ["posOrderType","posTableCode","posPickupAt","posDeliveryAddress","posDeliveryArea"])assert.match(ui,new RegExp(id));
 assert.match(ui,/order_type:orderType/);
});


test("POS sale, fulfillment and immutable receipt persist in one database transaction",()=>{
 const receiptCall=receiptSql.indexOf("v_receipt:=public.erp_get_pos_receipt(p_branch_id,v_sale_id,p_actor_user_id)");
 const fulfillmentEvent=receiptSql.indexOf("insert into public.pos_sale_fulfillment_events");
 const audit=receiptSql.indexOf("pos_order_fulfillment_created");
 const ret=receiptSql.indexOf("return v_response;",audit);
 assert.ok(receiptCall>fulfillmentEvent&&receiptCall<audit&&ret>receiptCall,
  "receipt must be persisted after sale/fulfillment creation and before the atomic RPC returns");
 assert.match(receiptSql,/v_receipt jsonb/i);
 assert.match(receiptSql,/POS_RECEIPT_PERSISTENCE_REQUIRED/i);
 assert.match(receiptSql,/'receipt_id',v_receipt->>'receipt_id'/i);
 assert.match(receiptSql,/'receipt_snapshot',v_receipt->'snapshot'/i);
 assert.match(receiptSql,/'receipt_immutable',true/i);
 assert.match(receiptSql,/public\.erp_get_pos_receipt\(p_branch_id,v_sale_id,p_actor_user_id\)/i);
 assert.match(receiptSql,/update public\.pos_sale_fulfillments set response=v_response where id=v_fulfillment_id/i);
 assert.match(receiptSql,/POS_FULFILLMENT_RESPONSE_PERSISTENCE_REQUIRED/i);
 const posSaleAction=edge.slice(edge.indexOf('if (action === "erp-create-pos-sale")'),
  edge.indexOf('if (action === "erp-list-kitchen-tickets")'));
 assert.match(posSaleAction,/data\.receipt_snapshot/i);
 assert.match(posSaleAction,/receipt_replayed:data\?\.idempotent_replay===true/i);
 assert.doesNotMatch(posSaleAction,/admin\.rpc\("erp_get_pos_receipt"/i,
  "POS checkout must return the receipt snapshot from its atomic RPC, not perform a second out-of-transaction read");
 assert.match(receiptSql,/revoke all on function public\.pos_create_order_with_fulfillment_atomic/i);
 assert.match(receiptSql,/grant execute on function public\.pos_create_order_with_fulfillment_atomic[\s\S]*?to service_role/i);
});
