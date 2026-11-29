import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const sql=await readFile(new URL("../../supabase/migrations/20261129104908_20261128103000_pos_shift_cash_workflow.sql",import.meta.url),"utf8");
test("T03/T08 migration scopes shift and cash data by tenant and branch",()=>{for(const x of ["pos_shift_cash_movements","pos_cash_reconciliation_snapshots","pos_shift_close_snapshots","foreign key(tenant_id,branch_id) references public.branches(tenant_id,id)","pos_actor_can_access_branch","b.id=p_branch_id and b.tenant_id=p_tenant_id","branch_assignments","ba.starts_on<=current_date","ba.ends_on>=current_date","force row level security","service_role_only"])assert.ok(sql.includes(x),"missing "+x);assert.ok(sql.includes("tm.role in ('tenant_owner','tenant_admin')"));assert.ok(!sql.includes("tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops')"),"group roles require explicit branch/region scope");});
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

const cashCheckoutSql=await readFile(new URL("../../supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql",import.meta.url),"utf8");
test("cash checkout resolves substitutions against each sale line before stock issue",()=>{
 const stockLoop=cashCheckoutSql.indexOf("for sold in",cashCheckoutSql.indexOf("Deduct stock from the approved, effective tenant BOM"));
 const refresh=cashCheckoutSql.indexOf("select items.value into input_item",stockLoop);
 const guard=cashCheckoutSql.indexOf("if sold.stock_tracking_enabled then",stockLoop);
 assert.ok(stockLoop>=0&&refresh>stockLoop&&guard>refresh,
  "each stock-tracked sale line must load its own cart substitutions before recipe issue");
});
test("cash checkout records final modifier-adjusted tender and defers KDS snapshot until transaction commit",()=>{
 assert.match(cashCheckoutSql,/update public\.pos_sales set subtotal_idr=adjusted_subtotal,[\s\S]*?total_idr=adjusted_subtotal-discount_idr/);
 assert.match(cashCheckoutSql,/insert into public\.pos_sale_tenders\(sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by\)[\s\S]*?select s\.id,s\.branch_id,1,'cash',s\.total_idr/);
 assert.match(cashCheckoutSql,/update public\.pos_shifts set expected_cash_idr=expected_cash_idr \+/);
 assert.match(cashCheckoutSql,/update public\.kitchen_ticket_items kti set[\s\S]*?modifier_snapshot=psi\.modifier_snapshot/);
 assert.match(cashCheckoutSql,/insert into public\.pos_idempotency_requests/);
});

test("POS stock issue uses the approved tenant BOM and tenant inventory scope, not global legacy recipes",()=>{
 for(const x of ["public.pos_actor_can_access_branch","public.tenant_recipe_scopes","public.tenant_product_catalog",
  "public.recipe_bom_versions","public.recipe_bom_lines","public.tenant_inventory_catalog",
  "public.inventory_uom_conversions","public.stock_movements","active_tenant_recipe_bom_required",
  "tenant_inventory_component_not_active","RECIPE_BOM_CYCLE_DETECTED","RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE"])
  assert.ok(cashCheckoutSql.includes(x),"missing tenant BOM guard "+x);
 assert.doesNotMatch(cashCheckoutSql,/public\.recipe_ingredients|public\.recipe_substitutions/,
  "POS checkout must not consume a global legacy recipe instead of the active tenant BOM");
 assert.match(cashCheckoutSql,/tenant_bom_substitution_not_supported/);
});

test("branch authorization helper uses a balanced SQL dollar-quoted body",()=>{
 assert.match(sql,/create or replace function public\.pos_actor_can_access_branch\([\s\S]*?\)\s*returns boolean language sql security invoker set search_path=''\s*as \$pos_actor_can_access_branch\$[\s\S]*?\n\$pos_actor_can_access_branch\$;/);
 assert.doesNotMatch(sql,/returns boolean language sql security invoker set search_path=''\s*as \$\s/);
});
