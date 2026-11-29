import test from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
const sql=await readFile(new URL("../../docs/implementation/sql/EXECUTIVE_SALES_APPROVAL_DRAFT.sql",import.meta.url),"utf8");
const approvals=await readFile(new URL("../../docs/implementation/sql/EXECUTIVE_APPROVAL_RPC_DRAFT.sql",import.meta.url),"utf8");
const officialSales=await readFile(new URL("../../supabase/migrations/20261129104905_20261128101500_executive_sales_monitor.sql",import.meta.url),"utf8");
test("Executive sales draft derives business date from branch timezone and cutoff",()=>{
 assert.match(sql,/business_day_cutoff time without time zone/);
 assert.match(sql,/s\.created_at at time zone b\.timezone/);
 assert.match(sql,/executive_pos_sales_fact/);
});
test("sales draft links POS sales, processed refunds, settlement and Finance journals",()=>{
 for(const name of ["pos_sales","refund_records","payment_settlement_items","payment_settlements","finance_journal_entries"])
  assert.match(sql,new RegExp("public\\."+name));
 assert.match(sql,/rr\.status='processed'/);
 assert.match(sql,/ps\.status='matched'/);
});
test("sales snapshot RPC is server-only and checks tenant and branch membership",()=>{
 assert.match(sql,/auth\.jwt\(\)->>'role',''\)\s*<>\s*'service_role'/);
 assert.match(sql,/tenant_memberships/);
 assert.match(sql,/branch_assignments/);
 assert.match(sql,/EXECUTIVE_BRANCH_SCOPE_DENIED/);
 assert.match(sql,/revoke all on function public\.executive_sales_monitor_snapshot/);
 assert.doesNotMatch(sql,/grant execute on function public\.executive_sales_monitor_snapshot[^;]*to authenticated/i);
});
test("draft cannot be applied as a migration accidentally",()=>{
 assert.match(sql,/DESIGN DRAFT ONLY/);
 assert.match(sql,/rollback;\s*$/i);
});
test("approval schema is separated from authoritative source entities",()=>{
 for(const name of ["executive_approval_policies","executive_approval_delegations","executive_approval_inbox","executive_approval_decisions"])
  assert.match(sql,new RegExp(name));
 assert.match(sql,/source_entity_id/);
 assert.match(sql,/source_version/);
});

test("approval draft exposes list, claim and decide RPCs only to service role",()=>{
 for(const name of ["list_pending_approvals","claim_approval","decide_approval"])
  assert.match(approvals,new RegExp("function public\\."+name));
 assert.match(approvals,/executive_approval_actor_has_role/);
 assert.match(approvals,/APPROVAL_STALE_VERSION/);
 assert.match(approvals,/APPROVAL_CLAIMED_BY_OTHER/);
 assert.match(approvals,/APPROVAL_SELF_APPROVAL_DENIED/);
 assert.match(approvals,/hr_approve_payroll_run/);
 assert.match(approvals,/erp_transition_purchase_requisition/);
 assert.match(approvals,/branch_operation_checklist_runs/);
 assert.doesNotMatch(approvals,/grant execute on function public\.decide_approval[^;]*to authenticated/i);
 assert.match(approvals,/rollback;\s*$/i);
});


test("official T01 migration seeds versioned business-day policies for existing and future branches",()=>{
 assert.match(officialSales,/insert into public\.branch_business_day_policies\(tenant_id,branch_id,cutoff_time,policy_version\)[\s\S]*?select b\.tenant_id,b\.id,time '00:00',1[\s\S]*?on conflict\(tenant_id,branch_id\) do nothing/i);
 assert.match(officialSales,/create or replace function public\.trg_seed_branch_business_day_policy/);
 assert.match(officialSales,/create trigger seed_branch_business_day_policy after insert on public\.branches/);
 assert.match(officialSales,/coalesce\(p\.policy_version,1\)/);
});
test("official T01 migration never fabricates a tender allocation when source tenders are missing",()=>{
 assert.match(officialSales,/coalesce\(t\.amount_idr,0\)::bigint tender_allocated_idr/);
 assert.doesNotMatch(officialSales,/when s\.payment_method='split' then 0 else s\.total_idr/);
});


test("official T01 never grants cross-tenant sales or cutoff access from platform_owner metadata alone",()=>{
 assert.doesNotMatch(officialSales,/v_platform_owner|raw_app_meta_data->'platform_owner'/);
 for(const name of ["executive_sales_monitor_snapshot","get_branch_business_day_cutoff","set_branch_business_day_cutoff"]){
  const start=officialSales.indexOf("create or replace function public."+name);
  const next=officialSales.indexOf("\ncreate or replace function public.",start+1);
  assert.ok(start>=0,name+" function must exist");
  const body=officialSales.slice(start,next<0?officialSales.length:next);
  assert.match(body,/tenant_memberships[\s\S]*?status='active'/);
  assert.match(body,/EXECUTIVE_TENANT_MEMBERSHIP_REQUIRED/);
 }
});


test("official T01 payment reconciliation requires real tender rows and matched non-cash settlements",()=>{
 assert.match(officialSales,/sum\(t\.amount_idr\) filter\(where t\.payment_method<>'cash'\)/);
 assert.match(officialSales,/coalesce\(t\.amount_idr,0\)::bigint tender_allocated_idr/);
 assert.match(officialSales,/non_cash_tender_idr>0 and matched_settlement_idr<>non_cash_tender_idr/);
 assert.match(officialSales,/'settlement_mismatch_count',v_settlement_mismatch/);
 assert.match(officialSales,/'settlements_balanced',v_settlement_mismatch=0/);
 assert.match(officialSales,/'settlement_reconciled',non_cash_tender_idr=0 or matched_settlement_idr=non_cash_tender_idr/);
});
