import test from "node:test";
import assert from "node:assert/strict";
import {evaluateCustomerSegment,refreshCustomerSegment,validateCustomerSegmentRule} from "../../src/crm-customer-segmentation.mjs";
import {createSupabaseCrmSegmentationAdapter} from "../../src/supabase-crm-segmentation-adapter.mjs";
const tenantId="tenant-a",customer={id:"customer-1",tenantId,status:"active"};
const metrics={tenantId,customerId:customer.id,reconciled:true,sourceRevision:"rev-17",
 lifetime_value_idr:125000,reconciled_order_count:4,net_loyalty_points:300,
 days_since_last_paid:12,first_paid_at:"2026-01-01T00:00:00.000Z",last_paid_at:"2026-11-01T00:00:00.000Z",
 marketing_consent:"granted",branch_id:"branch-a",customer_status:"active"};
test("segment rules accept only whitelisted fields/operators and bounded values",()=>{
 assert.deepEqual(validateCustomerSegmentRule({field:"lifetime_value_idr",op:"gte",value:100000}),
  {field:"lifetime_value_idr",op:"gte",value:100000});
 assert.throws(()=>validateCustomerSegmentRule({field:"raw_sql",op:"eq",value:"true"}),{code:"CRM_SEGMENT_FIELD_UNSUPPORTED"});
 assert.throws(()=>validateCustomerSegmentRule({field:"lifetime_value_idr",op:"contains",value:"1"}),{code:"CRM_SEGMENT_OPERATOR_UNSUPPORTED"});
 assert.throws(()=>validateCustomerSegmentRule({field:"lifetime_value_idr",op:"between",value:[100,10]}),{code:"CRM_SEGMENT_RULE_RANGE_INVALID"});
});
test("segment evaluation uses reconciled tenant metrics and consent only for marketing eligibility",()=>{
 const result=evaluateCustomerSegment({tenantId,customer,metrics,rules:[
  {field:"lifetime_value_idr",op:"gte",value:100000},
  {field:"reconciled_order_count",op:"gte",value:3},
  {field:"marketing_consent",op:"eq",value:"granted"}
 ]});
 assert.equal(result.matched,true);assert.equal(result.marketingEligible,true);
 const withdrawn=evaluateCustomerSegment({tenantId,customer,metrics:{...metrics,marketing_consent:"withdrawn"},
  rules:[{field:"lifetime_value_idr",op:"gte",value:100000}]});
 assert.equal(withdrawn.matched,true);assert.equal(withdrawn.marketingEligible,false);
});
test("segment evaluation rejects cross-tenant and unreconciled source metrics",()=>{
 assert.throws(()=>evaluateCustomerSegment({tenantId,customer:{...customer,tenantId:"tenant-b"},metrics,rules:[
  {field:"lifetime_value_idr",op:"gte",value:1}
 ]}),{code:"CRM_SEGMENT_CUSTOMER_SCOPE_MISMATCH"});
 assert.throws(()=>evaluateCustomerSegment({tenantId,customer,metrics:{...metrics,reconciled:false},rules:[
  {field:"lifetime_value_idr",op:"gte",value:1}
 ]}),{code:"CRM_SEGMENT_METRICS_UNRECONCILED"});
});
test("refresh delegates authorization then one atomic database operation",async()=>{
 const calls=[],result={status:"refreshed",snapshotId:"snapshot-1",tenantId,segmentId:"segment-1",
  evaluatedCustomerCount:2,matchedCount:1,sourceRevision:"tenant-revision-22"};
 const deps={
  authorize:async scope=>calls.push(["authorize",scope.tenantId,scope.action]),
  refreshSegmentAtomically:async scope=>{calls.push(["rpc",scope.tenantId,scope.segmentId,scope.idempotencyKey]);return result;}
 };
 const refreshed=await refreshCustomerSegment({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0001"},deps);
 assert.deepEqual(refreshed,{status:"refreshed",snapshotId:"snapshot-1",evaluatedCustomerCount:2,matchedCount:1,sourceRevision:"tenant-revision-22"});
 assert.deepEqual(calls,[["authorize",tenantId,"crm.customer_segment.refresh"],["rpc",tenantId,"segment-1","refresh-0001"]]);
});
test("refresh validates the complete result and never retries an idempotent duplicate",async()=>{
 const duplicate={status:"duplicate",snapshotId:"snapshot-1",tenantId,segmentId:"segment-1",
  evaluatedCustomerCount:2,matchedCount:1,sourceRevision:"tenant-revision-22"};
 let calls=0;
 const deps={authorize:async()=>{},refreshSegmentAtomically:async()=>{calls++;return duplicate;}};
 const result=await refreshCustomerSegment({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0001"},deps);
 assert.equal(result.status,"duplicate");assert.equal(calls,1);
 await assert.rejects(refreshCustomerSegment({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"short"},deps),{code:"CRM_SEGMENT_IDEMPOTENCY_KEY_INVALID"});
 await assert.rejects(refreshCustomerSegment({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0002"},
  {...deps,refreshSegmentAtomically:async()=>({...duplicate,tenantId:"tenant-b"})}),{code:"CRM_SEGMENT_REFRESH_RESULT_INVALID"});
});
test("Supabase adapter makes exactly one RPC call with tenant, actor, segment and idempotency scope",async()=>{
 const calls=[],client={rpc:async(name,args)=>{calls.push([name,args]);return {data:{status:"refreshed",snapshot_id:"snapshot-1",
  tenant_id:tenantId,segment_id:"segment-1",evaluated_customer_count:2,matched_count:1,source_revision:"rev-22"},error:null};}};
 const adapter=createSupabaseCrmSegmentationAdapter(client);
 const result=await adapter.refreshSegmentAtomically({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0001"});
 assert.equal(result.snapshotId,"snapshot-1");
 assert.deepEqual(calls,[["crm_refresh_customer_segment_atomic",{p_tenant_id:tenantId,p_segment_id:"segment-1",
  p_actor_user_id:"actor-1",p_idempotency_key:"refresh-0001"}]]);
});
test("Supabase adapter propagates database errors and rejects missing RPC clients",async()=>{
 const error={code:"42883",message:"function does not exist"};
 const adapter=createSupabaseCrmSegmentationAdapter({rpc:async()=>({data:null,error})});
 await assert.rejects(adapter.refreshSegmentAtomically({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0001"}),e=>e===error);
 assert.throws(()=>createSupabaseCrmSegmentationAdapter(null),{code:"CRM_SEGMENT_SUPABASE_CLIENT_REQUIRED"});
});
