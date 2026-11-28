import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const sql=await readFile(new URL("../../supabase/migrations/20261128103000_pos_shift_cash_workflow.sql",import.meta.url),"utf8");
test("T03/T08 migration scopes shift and cash data by tenant and branch",()=>{for(const x of ["pos_shift_cash_movements","pos_cash_reconciliation_snapshots","pos_shift_close_snapshots","foreign key(tenant_id,branch_id) references public.branches(tenant_id,id)","pos_actor_can_access_branch","b.id=p_branch and b.tenant_id=p_tenant","branch_assignments","ba.starts_on<=current_date","ba.ends_on>=current_date","force row level security","service_role_only"])assert.ok(sql.includes(x),"missing "+x);assert.ok(sql.includes("tm.role in ('tenant_owner','tenant_admin')"));assert.ok(!sql.includes("tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops')"),"group roles require explicit branch/region scope");});
test("shift open and close are atomic, audited and reject duplicate or pending states",()=>{for(const x of ["pos_open_shift_atomic","pos_close_shift_atomic","pg_advisory_xact_lock","pos_shift_already_open","pos_shift_pending_payments","pos_shift_close_race","for update","pos_shift_opened","pos_shift_closed","grant execute on function public.pos_open_shift_atomic","grant execute on function public.pos_close_shift_atomic"])assert.ok(sql.includes(x),"missing "+x);});
test("cash movement is idempotent and cash reconciliation derives expected drawer from source ledgers",()=>{for(const x of ["payload_fingerprint","cash_movement_idempotency_mismatch","pos_record_cash_movement_atomic","pos_reconcile_cash_drawer_atomic","public.pos_sales","public.pos_sale_tenders","public.refund_records","opening_cash_idr+v_sales+v_in-v_out-v_refunds","pos_shift_variance_approval_required","pos_cash_reconciled"])assert.ok(sql.includes(x),"missing "+x);});
test("all new POS RPCs are service-only",()=>{for(const x of ["pos_actor_can_access_branch","pos_open_shift_atomic","pos_record_cash_movement_atomic","pos_close_shift_atomic","pos_reconcile_cash_drawer_atomic"])assert.ok(sql.includes("revoke all on function public."+x),"missing revoke "+x);assert.ok(sql.trimEnd().endsWith("commit;"));});
test("supervisor approval scope resolves independently of admin_profiles row presence",()=>{
 assert.equal((sql.match(/into v_supervisor;/g)||[]).length,3);
 assert.ok((sql.match(/exists\(select 1 from public\.tenant_memberships tm where tm\.user_id=p_actor_user_id and tm\.tenant_id=p_tenant_id/g)||[]).length>=3);
 assert.ok(sql.includes("jp.code in ('branch_manager','area_manager','shift_lead','finance_controller','head_ops')"));
 assert.ok(!sql.includes("into v_supervisor from public.admin_profiles"),"a missing admin_profiles row must not suppress tenant/branch supervisor authorization");
});

test("cash movement, reconciliation and shift close block split-tender refunds until allocated",()=>{
 for(const x of ["pos_shift_pending_orders","pos_split_tender_refund_requires_allocation","pendingOrderCount',v_pending_orders","s.payment_method='split' and rr.status='processed'"])assert.ok(sql.includes(x),"missing "+x);
 assert.ok((sql.match(/pos_split_tender_refund_requires_allocation/g)||[]).length>=3,
  "cash movement, cash reconciliation and shift close must share the split-refund safety guard");
});
