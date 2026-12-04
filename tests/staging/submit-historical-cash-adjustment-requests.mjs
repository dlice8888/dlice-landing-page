import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { serviceRoleHeaders, isServiceRoleKey } from "./supabase-service-role-key.mjs";
const PROJECT_URL="https://higoadrzxnhzbbwhdbmh.supabase.co";
const TENANT_ID="00000000-0000-4000-8000-000000000001";
const BRANCH_ID="90000000-0000-4000-8000-000000000001";
const CASHIER_ID="378f02bc-2719-4b07-9107-4ce94299aa27";
const REASON="Prior-period adjustment for seven audited historical Cash sales (aggregate Rp700). Before approval, Finance Controller must document MATERIALITY=IMMATERIAL, FINANCIAL_STATEMENTS_ISSUED=YES/NO, TREATMENT=ADJUSTMENT_PERIOD_POSTING, and a substantive MATERIALITY_BASIS. Material errors must be rejected from this workflow and handled through retrospective restatement.";
const TARGETS=[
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
const periodId=process.env.FINANCE_ADJUSTMENT_PERIOD_ID||"";
const postingDate=process.env.FINANCE_ADJUSTMENT_POSTING_DATE||"";
assert.equal(base,PROJECT_URL,"Refusing to run outside exact D'Lice staging project");
assert.equal(process.env.CONFIRM_STAGING_MUTATIONS,"true","Explicit staging mutation confirmation required");
assert.equal(process.env.FINANCE_ADJUSTMENT_SUBMISSION_AUTHORIZED,"true","Explicit Finance adjustment submission authorization required");
assert.ok(isServiceRoleKey(key),"Valid staging service-role key required");
assert.match(periodId,/^[0-9a-f-]{36}$/i,"A real OPEN adjustment-period UUID is required");
assert.match(postingDate,/^\d{4}-\d{2}-\d{2}$/,"Posting date must be YYYY-MM-DD");
const headers={...serviceRoleHeaders(key),accept:"application/json"};
async function rows(table,filters,select="*"){
 const url=new URL(`\${base}/rest/v1/\${table}`);url.searchParams.set("select",select);
 for(const [k,v] of Object.entries(filters))url.searchParams.set(k,v);
 const response=await fetch(url,{headers});if(!response.ok)throw new Error(`Read \${table} failed HTTP \${response.status}`);
 const data=await response.json();assert.ok(Array.isArray(data));return data;
}
async function rpc(name,payload){
 const response=await fetch(`\${base}/rest/v1/rpc/\${name}`,{method:"POST",headers:{...headers,"content-type":"application/json"},body:JSON.stringify(payload)});
 const body=await response.json().catch(()=>({}));if(!response.ok)throw new Error(`\${name} failed HTTP \${response.status}: \${body.message||"no detail"}`);return body;
}
const [branches,sales,periods]=await Promise.all([
 rows("branches",{id:`eq.\${BRANCH_ID}`,tenant_id:`eq.\${TENANT_ID}`},"id,tenant_id,code,status"),
 rows("pos_sales",{id:`in.(\${TARGETS.map(x=>x[0]).join(",")})`},"id,transaction_code,branch_id,shift_id,cashier_user_id,total_idr,payment_method,payment_status,business_date"),
 rows("fiscal_periods",{id:`eq.\${periodId}`},"id,period_code,starts_on,ends_on,status"),
]);
assert.equal(branches.length,1);assert.equal(branches[0].code,"QA-DLICE-A");assert.equal(branches[0].status,"active");
assert.equal(sales.length,7,"All seven audited sales must exist");
assert.equal(periods.length,1,"Adjustment period must exist exactly once");
const period=periods[0];assert.equal(period.status,"open","Adjustment period must be OPEN");
assert.ok(postingDate>=period.starts_on&&postingDate<=period.ends_on,"Posting date must fall inside the OPEN adjustment period");
const saleById=new Map(sales.map(x=>[x.id,x]));
for(const [id,code] of TARGETS){
 const sale=saleById.get(id);assert.ok(sale);assert.equal(sale.transaction_code,code);
 assert.equal(sale.branch_id,BRANCH_ID);assert.equal(sale.cashier_user_id,CASHIER_ID);
 assert.equal(sale.payment_method,"cash");assert.equal(sale.payment_status,"paid");assert.equal(Number(sale.total_idr),100);
 assert.ok(sale.business_date);
}
const existing=await rows("finance_prior_period_adjustments",{sale_id:`in.(\${TARGETS.map(x=>x[0]).join(",")})`},
 "id,tenant_id,branch_id,sale_id,adjustment_period_id,posting_date,reason,created_by,status");
const existingBySale=new Map(existing.map(x=>[x.sale_id,x]));
for(const [saleId] of TARGETS){
 const sale=saleById.get(saleId),prior=existingBySale.get(saleId);
 if(prior){assert.equal(prior.tenant_id,TENANT_ID);assert.equal(prior.branch_id,BRANCH_ID);
  assert.equal(prior.adjustment_period_id,periodId);assert.equal(prior.posting_date,postingDate);
  assert.equal(prior.created_by,CASHIER_ID);assert.equal(prior.reason,REASON);
  assert.ok(["submitted","approved","posted"].includes(prior.status));}
 const [shifts,items,tenders,receipts,journals,idempotency]=await Promise.all([
  rows("pos_shifts",{id:`eq.\${sale.shift_id}`,branch_id:`eq.\${BRANCH_ID}`},"id,status,expected_cash_idr,counted_cash_idr,cash_variance_idr"),
  rows("pos_sale_items",{sale_id:`eq.\${saleId}`},"id"),
  rows("pos_sale_tenders",{sale_id:`eq.\${saleId}`},"id"),
  rows("pos_sale_receipts",{sale_id:`eq.\${saleId}`},"id"),
  rows("finance_journal_entries",{source_id:`eq.\${saleId}`},"id"),
  rows("pos_tender_idempotency_requests",{sale_id:`eq.\${saleId}`},"id"),
 ]);
 assert.equal(shifts.length,1);assert.equal(shifts[0].status,"closed");
 assert.equal(Number(shifts[0].expected_cash_idr),100);assert.equal(Number(shifts[0].counted_cash_idr),100);
 assert.equal(Number(shifts[0].cash_variance_idr),0);assert.equal(items.length,1);
 if(!prior){assert.equal(tenders.length,0);assert.equal(receipts.length,0);assert.equal(journals.length,0);assert.equal(idempotency.length,0);}
}
const evidence={status:"running",project:"dlice-staging",tenant_id:TENANT_ID,branch_id:BRANCH_ID,
 adjustment_period_id:periodId,posting_date:postingDate,transactions:[]};
for(const [saleId,code] of TARGETS){
 const result=await rpc("submit_finance_prior_period_adjustment",{
  p_tenant_id:TENANT_ID,p_branch_id:BRANCH_ID,p_sale_id:saleId,p_adjustment_period_id:periodId,
  p_posting_date:postingDate,p_created_by:CASHIER_ID,p_reason:REASON,
 });
 assert.ok(result.adjustment_id);assert.ok(result.approval_id);
 assert.ok(["submitted","approved","posted"].includes(result.status));
 assert.equal(result.adjustment_period_id,periodId);assert.equal(String(result.posting_date),postingDate);
 evidence.transactions.push({sale_id:saleId,transaction_code:code,adjustment_id:result.adjustment_id,
  approval_id:result.approval_id,status:result.status,idempotent_replay:result.idempotentReplay===true});
 console.log(`PASS adjustment approval request \${code}: \${result.status}`);
}
evidence.status="PASS";evidence.completed_at=new Date().toISOString();
await mkdir("artifacts",{recursive:true});
await writeFile("artifacts/historical-cash-adjustment-requests.json",JSON.stringify(evidence,null,2));
console.log("PASS: seven approval-bound prior-period adjustment requests created or safely replayed. No tender, receipt, Finance journal or shift snapshot was posted.");
