import assert from "node:assert/strict";
import { serviceRoleHeaders, isServiceRoleKey } from "./supabase-service-role-key.mjs";

const PROJECT_URL = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const TENANT_ID = "00000000-0000-4000-8000-000000000001";
const BRANCH_ID = "90000000-0000-4000-8000-000000000001";
const CASHIER_ID = "378f02bc-2719-4b07-9107-4ce94299aa27";
const REFERENCE = "historical-cash-prior-period-adjustment-2026-12-04";
const TARGETS = [
 ["a563f13d-5bfc-4c8a-b5c9-5854e491f2c8","POS-QA-DLICE-A-20261025-B0F49B"],
 ["289613a8-29e2-4545-aefb-c5b70e229609","POS-QA-DLICE-A-20261025-63E532"],
 ["10772b2d-c6c0-44f8-b2fe-2e9417a16dbe","POS-QA-DLICE-A-20261025-5F8048"],
 ["9c9c35b1-7455-4f01-ba5c-67855d53d0bf","POS-QA-DLICE-A-20261025-DB24A7"],
 ["8b0a6dd0-ba2c-4889-a951-95340e31afdf","POS-QA-DLICE-A-20261025-B59E6F"],
 ["ba4f1628-b8a2-4652-8748-ab89926f8cbb","POS-QA-DLICE-A-20261027-5DF7A0"],
 ["cbce8b2d-623b-45c8-9754-108903a02df9","POS-QA-DLICE-A-20261129-6B9780"],
];
const base=(process.env.STAGING_SUPABASE_URL||"").replace(/\/$/,"");
const key=process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY||"";
assert.equal(base,PROJECT_URL,"Refusing to run outside exact D'Lice staging project");
assert.equal(process.env.CONFIRM_STAGING_MUTATIONS,"true","Explicit staging mutation confirmation required");
assert.equal(process.env.FINANCE_ADJUSTMENTS_AUTHORIZED,"true","Finance prior-period adjustment authorization required");
assert.ok(isServiceRoleKey(key),"Valid staging service-role key from protected Environment required");
const headers={...serviceRoleHeaders(key),accept:"application/json"};
async function rows(table,filters,select="*"){
 const url=new URL(`\${base}/rest/v1/\${table}`);url.searchParams.set("select",select);
 for(const [name,value] of Object.entries(filters))url.searchParams.set(name,value);
 const response=await fetch(url,{headers});if(!response.ok)throw new Error(`Read \${table} failed: HTTP \${response.status}`);
 const data=await response.json();assert.ok(Array.isArray(data));return data;
}
async function rpcProbe(name,payload,expectedMessage){
 const response=await fetch(`\${base}/rest/v1/rpc/\${name}`,{method:"POST",headers:{...headers,"content-type":"application/json"},body:JSON.stringify(payload)});
 const body=await response.json().catch(()=>({}));assert.equal(response.status,404,`\${name} must reject unknown fixture without mutation`);
 assert.equal(body.message,expectedMessage,`\${name} is missing or not the reviewed fail-closed implementation`);
}
const branch=await rows("branches",{id:`eq.\${BRANCH_ID}`,tenant_id:`eq.\${TENANT_ID}`},"id,tenant_id,code,status");
assert.equal(branch.length,1);assert.equal(branch[0].code,"QA-DLICE-A");assert.equal(branch[0].status,"active");
const sales=await rows("pos_sales",{id:`in.(\${TARGETS.map(x=>x[0]).join(",")})`},
 "id,transaction_code,branch_id,shift_id,cashier_user_id,total_idr,payment_method,payment_status,business_date");
assert.equal(sales.length,TARGETS.length,"All seven allowlisted sales must exist");
const saleById=new Map(sales.map(x=>[x.id,x]));
for(const [id,code] of TARGETS){const sale=saleById.get(id);assert.ok(sale);assert.equal(sale.transaction_code,code);
 assert.equal(sale.branch_id,BRANCH_ID);assert.equal(sale.cashier_user_id,CASHIER_ID);
 assert.equal(sale.payment_method,"cash");assert.equal(sale.payment_status,"paid");assert.equal(Number(sale.total_idr),100);assert.ok(sale.business_date);}
const adjustments=await rows("finance_prior_period_adjustments",{sale_id:`in.(\${TARGETS.map(x=>x[0]).join(",")})`},
 "id,tenant_id,branch_id,sale_id,original_business_date,original_period_reference,adjustment_period_id,posting_date,amount_idr,created_by,status,approved_by,approved_at,finance_journal_entry_id");
assert.equal(adjustments.length,7,"All seven sales need explicit prior-period adjustment records");
const aggregateAmountIdr=adjustments.reduce((sum,item)=>sum+Number(item.amount_idr),0);
assert.equal(aggregateAmountIdr,700,"Materiality must be assessed on the aggregate seven-sale correction, Rp700");
const adjustmentBySale=new Map(adjustments.map(x=>[x.sale_id,x]));
const approvalRows=await rows("executive_approval_requests",{
 entity_id:`in.(\${adjustments.map(x=>x.id).join(",")})`,category:"eq.finance_prior_period_adjustment",entity_type:"eq.finance_prior_period_adjustment"
},"id,tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,required_roles,status,decided_by,source_version");
assert.equal(approvalRows.length,7,"Every adjustment needs one Finance Controller approval request");
const approvalPolicies=await rows("executive_approval_policies",{
 tenant_id:`eq.\${TENANT_ID}`,category:"eq.finance_prior_period_adjustment"
},"tenant_id,category,enabled,allow_self_approval,required_roles");
assert.equal(approvalPolicies.length,1,"Exactly one dedicated Finance Controller adjustment policy must exist");
assert.equal(approvalPolicies[0].enabled,true,"Finance adjustment approval policy must be enabled");
assert.equal(approvalPolicies[0].allow_self_approval,false,"Finance adjustment policy must prohibit self-approval");
assert.ok(approvalPolicies[0].required_roles.includes("finance_controller"),"Finance adjustment policy must require Finance Controller");
const approvalByEntity=new Map(approvalRows.map(x=>[x.entity_id,x]));
const decisions=await rows("executive_approval_decisions",{approval_id:`in.(\${approvalRows.map(x=>x.id).join(",")})`},
 "id,tenant_id,approval_id,actor_user_id,decision,reason,source_version");
assert.equal(decisions.length,7,"Every adjustment needs one immutable approval decision");
const decisionByApproval=new Map(decisions.map(x=>[x.approval_id,x]));
const periodIds=[...new Set(adjustments.map(x=>x.adjustment_period_id))];
const periods=await rows("fiscal_periods",{id:`in.(\${periodIds.join(",")})`},"id,period_code,starts_on,ends_on,status");
assert.equal(periods.length,periodIds.length,"Every adjustment period must exist");
const periodById=new Map(periods.map(x=>[x.id,x]));
const approverIds=[...new Set(approvalRows.map(x=>x.decided_by))];
assert.ok(approverIds.every(Boolean),"All approvals must identify a decision maker");
const memberships=await rows("tenant_memberships",{tenant_id:`eq.\${TENANT_ID}`,user_id:`in.(\${approverIds.join(",")})`,status:"eq.active"},"user_id,role,permissions,status");
assert.equal(memberships.length,approverIds.length,"Each Finance Controller must retain active tenant membership");
const assignments=await rows("branch_assignments",{branch_id:"eq."+BRANCH_ID,user_id:"in.("+approverIds.join(",")+")",employment_status:"eq.active"},"user_id,job_position_id,starts_on,ends_on,employment_status");
const jobIds=[...new Set(assignments.map(x=>x.job_position_id))];
const jobs=jobIds.length?await rows("job_positions",{id:"in.("+jobIds.join(",")+")"},"id,code"):[];
const jobById=new Map(jobs.map(x=>[x.id,x.code]));
const today=new Date().toISOString().slice(0,10);
for(const [saleId] of TARGETS){
 const sale=saleById.get(saleId),a=adjustmentBySale.get(saleId);assert.ok(a,`Missing adjustment for \${saleId}`);
 assert.equal(a.tenant_id,TENANT_ID);assert.equal(a.branch_id,BRANCH_ID);assert.equal(a.created_by,CASHIER_ID);
 assert.equal(a.original_business_date,sale.business_date);assert.equal(Number(a.amount_idr),Number(sale.total_idr));
 assert.ok(["approved","posted"].includes(a.status),`Adjustment \${a.id} is not approved`);
 const approval=approvalByEntity.get(a.id);assert.ok(approval,`Missing approval request for \${a.id}`);
 assert.equal(approval.status,"approved");assert.equal(approval.branch_id,BRANCH_ID);
 assert.equal(approval.created_by,CASHIER_ID);assert.ok(approval.required_roles.includes("finance_controller"));assert.notEqual(approval.decided_by,CASHIER_ID);
 const decision=decisionByApproval.get(approval.id);assert.ok(decision);
 assert.equal(decision.decision,"approve");assert.equal(decision.actor_user_id,approval.decided_by);
 assert.equal(Number(decision.source_version),Number(approval.source_version));
 // A material prior-period error is not eligible for this adjustment-period
 // posting path. The Finance Controller must document the aggregate assessment
 // and the treatment in the immutable approval decision before any write.
 const decisionReason=String(decision.reason||"");
 assert.match(decisionReason,/AGGREGATE_AMOUNT_IDR\s*=\s*700/i,"Approval must assess all seven sales together (Rp700)");
 assert.match(decisionReason,/MATERIALITY\s*=\s*IMMATERIAL/i,"Material errors must use a retrospective-restatement process, not this posting path");
 assert.match(decisionReason,/FINANCIAL_STATEMENTS_ISSUED\s*=\s*(YES|NO)/i,"Approval must record whether prior statements were issued");
 assert.match(decisionReason,/TREATMENT\s*=\s*ADJUSTMENT_PERIOD_POSTING/i,"Approval must record the selected adjustment-period treatment");
 assert.match(decisionReason,/MATERIALITY_BASIS\s*=\s*\S[\s\S]{19,}/i,"Approval must document a substantive quantitative/qualitative materiality basis");
 assert.ok(decisionReason.length<=1000,"Approval rationale must fit the immutable decision record limit");
 assert.equal(a.approved_by,approval.decided_by);assert.ok(a.approved_at);
 const member=memberships.find(x=>x.user_id===approval.decided_by);assert.ok(member);
 const permissionLimit=Number(member.permissions?.approval_limit_idr||0);
 assert.ok(permissionLimit>=Number(a.amount_idr),`Finance Controller approval limit is insufficient for \${a.id}`);
 const directRole=member.role==="finance_controller";
 const assignment=assignments.find(x=>x.user_id===approval.decided_by && jobById.get(x.job_position_id)==="finance_controller"
  && x.starts_on<=today && (!x.ends_on||x.ends_on>=today));
 assert.ok(directRole||assignment,`Approver \${approval.decided_by} has no active Finance Controller role for QA-DLICE-A`);
 const period=periodById.get(a.adjustment_period_id);assert.ok(period);
 assert.ok(a.posting_date>=period.starts_on&&a.posting_date<=period.ends_on);
 if(a.status==="approved")assert.equal(period.status,"open","Unposted adjustment period must remain OPEN");
}
await rpcProbe("pos_backfill_historical_cash_adjustment_atomic",{
 p_adjustment_id:"00000000-0000-4000-8000-000000000000",p_approval_id:"00000000-0000-4000-8000-000000000000",
 p_approval_decision_id:"00000000-0000-4000-8000-000000000000",p_actor_user_id:CASHIER_ID,
 p_reference:REFERENCE,p_idempotency_key:"historical-adjustment-probe-00000001"
},"POS_HISTORICAL_ADJUSTMENT_NOT_FOUND");
await rpcProbe("pos_reconcile_historical_cash_shift_atomic",{
 p_shift_id:"00000000-0000-4000-8000-000000000000",p_reference:REFERENCE
},"POS_HISTORICAL_SHIFT_NOT_IN_APPROVED_REPAIR_SET");
console.log(`PASS read-only preflight: \${sales.length} sales, \${adjustments.length} approved adjustments, \${decisions.length} approval decisions, aggregate Rp\${aggregateAmountIdr}, \${periodIds.length} adjustment periods.`);
if(process.argv.includes("--preflight-only"))process.exit(0);
await import("./historical-cash-tender-backfill.mjs");
