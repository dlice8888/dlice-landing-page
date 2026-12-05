import test from "node:test";
import assert from "node:assert/strict";
import {resolvePurchaseOrderApprovalRequirements,submitPurchaseOrder,approvePurchaseOrder,rejectPurchaseOrder,issuePurchaseOrder,cancelPurchaseOrder} from "../../src/procurement-po-approval-workflow.mjs";
import {createSupabasePurchaseOrderAdapter} from "../../src/supabase-purchase-order-adapter.mjs";

const scope={tenantId:"tenant-a",branchId:"branch-a",purchaseOrderId:"po-1",actorId:"buyer-1",idempotencyKey:"po-action-0001",expectedVersion:2};
const policies=[
 {id:"wildcard",tenantId:"tenant-a",branchIds:null,categoryId:"*",status:"approved",effectiveFrom:"2026-01-01",minAmountIdr:0,maxAmountIdr:null,priority:1,requiredRole:"finance",requiredApprovals:1,policyVersion:1},
 {id:"branch-food",tenantId:"tenant-a",branchIds:["branch-a"],categoryId:"food",status:"approved",effectiveFrom:"2026-01-01",minAmountIdr:100000,maxAmountIdr:5000000,priority:2,requiredRole:"finance",requiredApprovals:2,policyVersion:4}
];

test("approval preview resolves branch/category/value policy and separation of duties",()=>{
 const r=resolvePurchaseOrderApprovalRequirements({tenantId:"tenant-a",branchId:"branch-a",asOf:"2026-11-29",
  totalAmountIdr:1200000,lines:[{categoryId:"food",lineTotalIdr:900000},{categoryId:"packaging",lineTotalIdr:300000}],policies});
 assert.equal(r.totalAmountIdr,1200000);assert.equal(r.approvalCount,2);assert.equal(r.separationOfDuties,true);
 assert.equal(r.requirements.find(x=>x.categoryId==="food").policyId,"branch-food");
 assert.equal(r.requirements.find(x=>x.categoryId==="packaging").policyId,"wildcard");
 assert.equal(r.advisoryOnly,true);
});

test("approval preview fails closed for missing, ambiguous or out-of-range policy",()=>{
 assert.throws(()=>resolvePurchaseOrderApprovalRequirements({tenantId:"tenant-a",branchId:"branch-a",asOf:"2026-11-29",
  totalAmountIdr:900000,lines:[{categoryId:"food",lineTotalIdr:900000}],policies:[]}),{code:"PROCUREMENT_PO_APPROVAL_POLICY_MISSING"});
 assert.throws(()=>resolvePurchaseOrderApprovalRequirements({tenantId:"tenant-a",branchId:"branch-a",asOf:"2026-11-29",
  totalAmountIdr:900000,lines:[{categoryId:"food",lineTotalIdr:900000}],policies:[...policies,{...policies[1],id:"conflict"}]}),
  {code:"PROCUREMENT_PO_APPROVAL_POLICY_AMBIGUOUS"});
 assert.throws(()=>resolvePurchaseOrderApprovalRequirements({tenantId:"tenant-a",branchId:"branch-a",asOf:"2026-11-29",
  totalAmountIdr:6000000,lines:[{categoryId:"food",lineTotalIdr:6000000}],policies:[policies[1]]}),{code:"PROCUREMENT_PO_APPROVAL_POLICY_MISSING"});
});

test("approval preview rejects header/line total mismatch and cross-tenant policy",()=>{
 assert.throws(()=>resolvePurchaseOrderApprovalRequirements({tenantId:"tenant-a",branchId:"branch-a",asOf:"2026-11-29",
  totalAmountIdr:10,lines:[{categoryId:"food",lineTotalIdr:11}],policies}),{code:"PROCUREMENT_PO_TOTAL_MISMATCH"});
 assert.throws(()=>resolvePurchaseOrderApprovalRequirements({tenantId:"tenant-a",branchId:"branch-a",asOf:"2026-11-29",
  totalAmountIdr:100,lines:[{categoryId:"food",lineTotalIdr:100}],policies:policies.map(p=>({...p,tenantId:"tenant-b"}))}),
  {code:"PROCUREMENT_PO_APPROVAL_POLICY_MISSING"});
});

const resultFor=(scope,status,extra={})=>({tenantId:scope.tenantId,branchId:scope.branchId,purchaseOrderId:scope.purchaseOrderId,
 status,version:scope.expectedVersion+1,transitionId:"transition-1",auditEventId:"audit-1",...extra});
test("PO transitions use one atomic scoped RPC and require audit evidence",async()=>{
 const calls=[],deps={authorizePurchaseOrderAction:async s=>calls.push(["authorize",s.action]),
  transitionPurchaseOrderAtomically:async s=>{calls.push(["rpc",s.action]);return resultFor(s,
   s.action==="submit"?"submitted":s.action==="approve"?"approved":s.action==="reject"?"rejected":s.action==="issue"?"ordered":"cancelled",
   s.action==="approve"?{approvalCount:1,requiredApprovals:1,policySnapshotVersion:"policy-v4"}:
   s.action==="issue"?{poNumber:"PO-2026-0001",issuedAt:"2026-11-29T00:00:00Z"}:{});}};
 assert.equal((await submitPurchaseOrder(scope,deps)).status,"submitted");
 assert.equal((await approvePurchaseOrder({...scope,reason:"Threshold approval"},deps)).status,"approved");
 assert.equal((await rejectPurchaseOrder({...scope,reason:"Supplier quote mismatch"},deps)).status,"rejected");
 assert.equal((await issuePurchaseOrder(scope,deps)).status,"ordered");
 assert.equal((await cancelPurchaseOrder({...scope,reason:"Duplicate PO request"},deps)).status,"cancelled");
 assert.equal(calls.filter(x=>x[0]==="rpc").length,5);
});

test("two-person approvals can remain submitted until the policy threshold is met",async()=>{
 const deps={authorizePurchaseOrderAction:async()=>{},
  transitionPurchaseOrderAtomically:async s=>resultFor(s,"submitted",{approvalCount:1,requiredApprovals:2,policySnapshotVersion:"policy-v4"})};
 const result=await approvePurchaseOrder({...scope,reason:"First independent approval"},deps);
 assert.equal(result.status,"submitted");
 assert.equal(result.approvalCount,1);
});

test("PO transition rejects invalid approval evidence, stale versions and short reasons",async()=>{
 const deps={authorizePurchaseOrderAction:async()=>{},
  transitionPurchaseOrderAtomically:async s=>resultFor(s,"approved",{approvalCount:0,requiredApprovals:2,policySnapshotVersion:""})};
 await assert.rejects(approvePurchaseOrder({...scope,reason:"Approve this PO"},deps),{code:"PROCUREMENT_PO_APPROVAL_EVIDENCE_MISSING"});
 await assert.rejects(approvePurchaseOrder({...scope,reason:"ok"},deps),{code:"PROCUREMENT_PO_REASON_REQUIRED"});
 await assert.rejects(submitPurchaseOrder({...scope,expectedVersion:-1},deps),{code:"PROCUREMENT_PO_VERSION_REQUIRED"});
});

test("Supabase adapter calls one RPC with scoped arguments and propagates database errors",async()=>{
 const calls=[],client={rpc:async(name,args)=>{calls.push([name,args]);return {data:{tenant_id:"tenant-a",branch_id:"branch-a",purchase_order_id:"po-1",
  status:"submitted",version:3,transition_id:"t-1",audit_event_id:"a-1",approval_count:1,required_approvals:2},error:null};}};
 const adapter=createSupabasePurchaseOrderAdapter(client);
 const r=await adapter.transitionPurchaseOrderAtomically({...scope,action:"submit",decision:null,reason:""});
 assert.equal(r.status,"submitted");
 assert.deepEqual(calls,[["procurement_transition_purchase_order_atomic",{p_tenant_id:"tenant-a",p_branch_id:"branch-a",
  p_purchase_order_id:"po-1",p_actor_user_id:"buyer-1",p_action:"submit",p_decision:null,p_reason:"",
  p_expected_version:2,p_idempotency_key:"po-action-0001"}]]);
 const error={code:"42883",message:"function does not exist"};
 await assert.rejects(createSupabasePurchaseOrderAdapter({rpc:async()=>({data:null,error})}).transitionPurchaseOrderAtomically(scope),e=>e===error);
});
