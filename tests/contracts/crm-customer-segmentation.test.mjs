import test from "node:test";
import assert from "node:assert/strict";
import {evaluateCustomerSegment,refreshCustomerSegment,validateCustomerSegmentRule} from "../../src/crm-customer-segmentation.mjs";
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
test("refresh persists a complete idempotent tenant snapshot and audit in one transaction",async()=>{
 const calls=[],db={
  withTenantTransaction:async(scope,fn)=>fn({scope}),
  authorize:async(tx,scope)=>calls.push(["authorize",scope.tenantId]),
  findRefreshByIdempotencyKey:async()=>null,
  loadSegmentForUpdate:async()=>({id:"segment-1",tenantId,status:"active",matchMode:"all",ruleVersion:2,
   rules:[{field:"lifetime_value_idr",op:"gte",value:100000}]}),
  loadActiveSegmentCustomers:async()=>[customer,{id:"customer-2",tenantId,status:"active"}],
  loadReconciledCustomerMetrics:async(tx,{customerId})=>customerId==="customer-1"?metrics:{
   tenantId,customerId,reconciled:true,sourceRevision:"rev-18",lifetime_value_idr:1000,
   reconciled_order_count:1,net_loyalty_points:0,days_since_last_paid:90,
   first_paid_at:"2026-01-01T00:00:00.000Z",last_paid_at:"2026-01-01T00:00:00.000Z",
   marketing_consent:"withdrawn",branch_id:"branch-a",customer_status:"active"
  },
  computeSegmentSourceRevision:async()=>"tenant-revision-22",
  replaceSegmentMembershipSnapshot:async(tx,payload)=>{
   calls.push(["persist",payload.members.length,payload.evaluatedCustomerCount]);
   return {id:"snapshot-1",tenantId,segmentId:"segment-1",matchedCount:payload.members.length,sourceRevision:payload.sourceRevision};
  },
  appendAudit:async(tx,event)=>calls.push(["audit",event.action])
 };
 const result=await refreshCustomerSegment({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0001"},db);
 assert.equal(result.status,"refreshed");assert.equal(result.evaluatedCustomerCount,2);assert.equal(result.matchedCount,1);
 assert.deepEqual(calls,[["authorize",tenantId],["persist",1,2],["audit","crm.customer_segment.refreshed"]]);
 db.findRefreshByIdempotencyKey=async()=>({id:"snapshot-1",matchedCount:1});
 const replay=await refreshCustomerSegment({tenantId,segmentId:"segment-1",actorId:"actor-1",idempotencyKey:"refresh-0001"},db);
 assert.equal(replay.status,"duplicate");assert.equal(replay.snapshotId,"snapshot-1");
});
