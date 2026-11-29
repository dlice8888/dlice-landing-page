import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const base=await readFile(new URL("../../docs/implementation/sql/ORDER_MANAGEMENT_WORKFLOWS_DRAFT.sql",import.meta.url),"utf8");
const routing=await readFile(new URL("../../docs/implementation/sql/ORDER_ROUTING_AVAILABILITY_DRAFT.sql",import.meta.url),"utf8");
test("unified queue unions POS and online canonical sources under tenant and branch scope",()=>{assert.match(base,/unified_order_queue_source/);assert.match(base,/union all/);assert.match(base,/list_unified_order_queue/);assert.match(base,/ORDER_BRANCH_SCOPE_DENIED/);});
test("business order number uses tenant and branch business timezone with daily sequence",()=>{assert.match(base,/business_order_number/);assert.match(base,/order_business_number_sequences/);assert.match(base,/pg_advisory_xact_lock/);assert.match(base,/DLC-/);assert.match(base,/business_day_cutoff/);});
test("timeline stores append-only source event identity and optimistic version",()=>{assert.match(base,/order_timeline_events/);assert.match(base,/unique\(tenant_id,source,source_event_id\)/);assert.match(base,/ORDER_TIMELINE_STALE_VERSION/);assert.match(base,/order_status_history/);});
test("customer history and cancellation are token scoped with reservation release and refund request",()=>{assert.match(base,/tracking_token_hash/);assert.match(base,/extensions\.digest\(p_tracking_token,'sha256'\)/);assert.match(base,/order_cancellation_requests/);assert.match(base,/order_reservations/);assert.match(base,/refund_requested/);});
test("notification outbox has consent, leasing, retry and dead-letter states",()=>{assert.match(base,/order_notification_preferences/);assert.match(base,/order_notification_outbox/);assert.match(base,/skip locked/);assert.match(base,/dead_letter/);assert.match(base,/order_notification_attempts/);});
test("availability and routing use branch local time, postal areas and atomic capacity reservations",()=>{assert.match(routing,/branch_operating_hours/);assert.match(routing,/branch_operating_exceptions/);assert.match(routing,/branch_service_areas/);assert.match(routing,/branch_product_capacity/);assert.match(routing,/for update/);assert.match(routing,/NO_ELIGIBLE_BRANCH_CAPACITY/);assert.match(routing,/release_order_branch_capacity/);});
test("all order SQL design files remain rollback-only drafts",()=>{assert.match(base,/DESIGN DRAFT ONLY/);assert.match(base,/rollback;\s*$/i);assert.match(routing,/DESIGN DRAFT ONLY/);assert.match(routing,/rollback;\s*$/i);});

test("Order actor RPC signatures match adapter payloads and append-only/internal tables are protected",()=>{
 assert.match(base,/generate_business_order_number\(\s*p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_order_id uuid,p_idempotency_key text/);
 assert.match(base,/list_order_timeline\(p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_order_id uuid\)/);
 assert.match(base,/p_actor_user_id is null or not public\.pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/);
 assert.match(base,/foreach t in array array\[[\s\S]*?'order_business_number_sequences'/);
 assert.match(base,/revoke update,delete on public\.order_timeline_events,public\.order_notification_attempts from service_role/);
 assert.match(base,/values\(p_actor_user_id,'business_order_number_generated'/);
});

test("order draft creates sequence dependency before applying RLS and uses deployed branch key",()=>{
 const sequence=base.indexOf("create table if not exists public.order_business_number_sequences");
 const rls=base.indexOf("do $$ declare t text;");
 assert.ok(sequence>=0&&rls>sequence,"sequence relation exists before the RLS loop");
 assert.match(base,/on public\.orders\(branch_id,business_order_number\)/);
 assert.match(base,/add column if not exists business_day_cutoff time not null default time '18:00'/);
 assert.match(base,/grant execute on function public\.generate_business_order_number\(uuid,uuid,uuid,uuid,text\) to service_role/);
 assert.match(base,/grant execute on function public\.list_order_timeline\(uuid,uuid,uuid,uuid\) to service_role/);
});
test("timeline idempotent replay returns prior event before optimistic version rejection",()=>{
 const lookup=base.indexOf("select * into v_event from public.order_timeline_events");
 const stale=base.indexOf("ORDER_TIMELINE_STALE_VERSION");
 assert.ok(lookup>=0&&stale>lookup);
 assert.match(base,/ORDER_TIMELINE_IDEMPOTENCY_COLLISION/);
});

test("timeline persists caller idempotency key and rejects collisions across source events",()=>{
 assert.match(base,/idempotency_key text not null/);
 assert.match(base,/unique\(tenant_id,order_id,idempotency_key\)/);
 assert.match(base,/p_order_id::text\|\|':'\|\|p_idempotency_key/);
 assert.match(base,/ORDER_TIMELINE_IDEMPOTENCY_COLLISION/);
 assert.match(base,/ORDER_TIMELINE_IDEMPOTENCY_CONFLICT/);
});

const adapter=await readFile(new URL("../../src/supabase-order-workflow-adapter.mjs",import.meta.url),"utf8");
const posShift=await readFile(new URL("../../supabase/migrations/20261129104908_20261128103000_pos_shift_cash_workflow.sql",import.meta.url),"utf8");
const orderStateMigration=await readFile(new URL("../../supabase/migrations/20261129104911_20261128103500_order_state_transition_atomic.sql",import.meta.url),"utf8");
test("all Order adapter RPCs have one exact SQL declaration and service-role grant across both drafts",()=>{
 const sql=base+"\n"+routing+"\n"+orderStateMigration;
 const adapterCalls=[...new Set([...adapter.matchAll(/call\("([a-z0-9_]+)"/g)].map(m=>m[1]))].sort();
 const declarations=[...sql.matchAll(/create or replace function public\.([a-z0-9_]+)\s*\(([\s\S]*?)\)\s*returns/gi)].map(m=>({name:m[1],args:m[2].split(",").filter(x=>x.trim()).length}));
 const grants=[...sql.matchAll(/grant execute on function public\.([a-z0-9_]+)\(([^)]*)\)\s+to service_role/gi)].map(m=>({name:m[1],args:m[2].split(",").filter(x=>x.trim()).length}));
 assert.equal(adapterCalls.length,13);
 for(const name of adapterCalls){
  const matches=declarations.filter(x=>x.name===name);
  assert.equal(matches.length,1,name+" must have exactly one SQL declaration");
  const grantMatches=grants.filter(x=>x.name===name);
  assert.equal(grantMatches.length,1,name+" must have exactly one service_role grant");
  assert.equal(grantMatches[0].args,matches[0].args,name+" grant signature must match declaration");
 }
});
test("Order draft dependency on branch authorization is supplied by the preceding POS shift migration",()=>{
 assert.match(base,/pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/);
 assert.match(posShift,/create or replace function public\.pos_actor_can_access_branch\(p_actor_user_id uuid,p_tenant_id uuid,p_branch_id uuid\)/);
 assert.match(posShift,/revoke all on function public\.pos_actor_can_access_branch\(uuid,uuid,uuid\) from public,anon,authenticated/);
 assert.match(posShift,/grant execute on function public\.pos_actor_can_access_branch\(uuid,uuid,uuid\) to service_role/);
});

test("Order draft dynamic RLS block uses a valid matching dollar-quote delimiter",()=>{
 assert.match(base,/do \$\$ declare t text; begin[\s\S]*?end \$\$;/);
 assert.doesNotMatch(base,/end \$(?!\$);/);
});

test("routing requires approved tenant catalog and effective branch product availability",()=>{
 assert.ok((routing.match(/mapping_status='approved'/g)||[]).length>=2,"quote and reservation both require approved tenant catalog membership");
 assert.ok((routing.match(/public\.branch_product_availability/g)||[]).length>=2,"quote and reservation both enforce branch availability");
 assert.match(routing,/a\.starts_at is null or a\.starts_at<=v_slot/);
 assert.match(routing,/a\.ends_at is null or a\.ends_at>v_slot/);
 assert.match(routing,/a\.starts_at is null or a\.starts_at<=v_service_at/);
 assert.match(routing,/a\.ends_at is null or a\.ends_at>v_service_at/);
});
test("automatic routing cannot cross tenant scope or overwrite a preassigned branch",()=>{
 assert.match(routing,/existing_branch\.tenant_id=p_tenant_id/);
 assert.match(routing,/v_order\.branch_id is null or a\.branch_id=v_order\.branch_id/);
 assert.doesNotMatch(routing,/branch_selection_source='staff_assignment'/);
});
test("capacity release is once-only and replay-safe",()=>{
 assert.match(base,/capacity_released_at timestamptz/);
 assert.match(routing,/capacity_released_at is not null[\s\S]*?idempotentReplay',true/);
 assert.match(routing,/set capacity_released_at=now\(\) where id=v_decision\.id and capacity_released_at is null/);
});


test("trusted cancellation capacity release remains service-role-only when actor is absent",()=>{
 const release=routing.slice(routing.indexOf("create or replace function public.release_order_branch_capacity"));
 assert.match(release,/auth\.jwt\(\)->>'role'.*service_role/);
 assert.match(release,/p_actor_user_id is not null and not public\.pos_actor_can_access_branch/);
 const reserve=routing.slice(routing.indexOf("create or replace function public.reserve_order_branch"),routing.indexOf("create or replace function public.release_order_branch_capacity"));
 assert.match(reserve,/p_actor_user_id is null or not exists/);
});

test("timeline status changes delegate to canonical state machine and carry payment/handover evidence",()=>{
 const timeline=base.slice(base.indexOf("create or replace function public.append_order_timeline_event"),base.indexOf("create or replace function public.list_order_timeline"));
 assert.match(timeline,/public\.pos_transition_order_state_atomic/);
 assert.match(timeline,/v_order\.state_version/);
 assert.doesNotMatch(timeline,/update public\.orders set payment_status=/);
 assert.doesNotMatch(timeline,/update public\.orders set operational_status=/);
 assert.doesNotMatch(timeline,/update public\.orders set fulfillment_status=/);
 assert.match(adapter,/p_payment_evidence_type:i\.paymentEvidenceType/);
 assert.match(adapter,/p_handover_acknowledgement:i\.handoverAcknowledgement/);
});

test("online checkout uses branch-local cutoff rather than a fixed global cutoff",()=>{
 const lower=base.toLowerCase();
 const start=lower.indexOf("create or replace function public.create_order_with_reservations");
 const end=lower.indexOf("alter table public.orders drop constraint",start);
 const checkout=base.slice(start,end);
 assert.match(checkout,/business_day_cutoff/);
 assert.match(checkout,/v_now_local::time>=coalesce\(v_branch\.business_day_cutoff,time '18:00'\)/);
});

test("automatic branch reservation enforces the same branch-local cutoff lead time as availability quotes",()=>{
 assert.match(routing,/v_cutoff:=v_hours\.cutoff_minutes/);
 assert.match(routing,/v_service_at<now\(\)\+make_interval\(mins=>coalesce\(v_cutoff,0\)\)/);
 assert.match(routing,/v_cutoff:=0;v_hours:=null;v_exception:=null/);
});

test("customer cancellation is a token-scoped request and cannot mutate order state",()=>{
 const cancel=base.slice(base.indexOf("create or replace function public.cancel_order_with_compensations"),base.indexOf("create or replace function public.claim_order_notification_outbox"));
 assert.match(cancel,/p_action text,p_expected_version integer,p_cancellation_request_id uuid/);
 assert.match(cancel,/ORDER_CANCEL_IDENTITY_AMBIGUOUS/);
 assert.match(cancel,/ORDER_CANCEL_STALE_VERSION/);
 assert.match(cancel,/ORDER_CANCEL_IDEMPOTENCY_PAYLOAD_MISMATCH/);
 assert.match(cancel,/decision_idempotency_key=p_idempotency_key/);
 assert.match(cancel,/'actor_user_id',p_actor_user_id/);
 assert.match(cancel,/decision_result=v_result/);
 assert.match(cancel,/decided_by=p_actor_user_id/);
 assert.match(cancel,/cancellation_pending/);
 assert.match(cancel,/when v_existing\.status='rejected' then v_order\.operational_status/);
 assert.doesNotMatch(cancel,/update public\.orders set operational_status=/);
 assert.doesNotMatch(cancel,/insert into public\.order_status_history/);
});
test("staff approval delegates operational and fulfillment transitions to canonical state machine",()=>{
 const cancel=base.slice(base.indexOf("create or replace function public.cancel_order_with_compensations"),base.indexOf("create or replace function public.claim_order_notification_outbox"));
 assert.match(cancel,/pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,v_order\.branch_id\)/);
 assert.match(cancel,/public\.pos_transition_order_state_atomic\([\s\S]*?'order','cancelled'/);
 assert.match(cancel,/public\.pos_transition_order_state_atomic\([\s\S]*?'fulfillment','cancelled'/);
 assert.match(cancel,/p_expected_version\+1/);
 assert.match(cancel,/ORDER_CANCEL_DECISION_IDEMPOTENCY_MISMATCH/);
});
test("refund compensation uses remaining paid balance and creates one amount-bound request",()=>{
 const cancel=base.slice(base.indexOf("create or replace function public.cancel_order_with_compensations"),base.indexOf("create or replace function public.claim_order_notification_outbox"));
 assert.match(cancel,/payment_status in \('paid','partially_refunded'\)/);
 assert.match(cancel,/r\.status in \('requested','approved','processed'\)/);
 assert.match(cancel,/rr\.status in \('requested','approved','submitted'\)/);
 assert.match(cancel,/v_refund_amount:=greatest\(least\(v_paid_amount,v_order\.product_subtotal_idr\)-v_already_refunded,0\)/);
 assert.match(cancel,/release_order_branch_capacity/);
 assert.match(cancel,/order_reservations set status='released'/);
 assert.match(cancel,/rr\.refund_record_id is null/);
 assert.match(base,/create or replace function public\.materialize_order_cancellation_refund/);
 assert.match(base,/create or replace function public\.sync_order_cancellation_refund_from_ledger/);
 assert.match(base,/trg_sync_order_cancellation_refund_from_ledger/);
 assert.match(base,/elsif new\.status='requested' then/);
});
test("cancellation is optimistic-locked and auditable without bypassing canonical transitions",()=>{
 const cancel=base.slice(base.indexOf("create or replace function public.cancel_order_with_compensations"),base.indexOf("create or replace function public.claim_order_notification_outbox"));
 assert.match(cancel,/ORDER_CANCEL_EXPECTED_VERSION_REQUIRED/);
 assert.match(cancel,/ORDER_CANCEL_STALE_VERSION/);
 assert.match(cancel,/order\.cancellation\.requested/);
 assert.doesNotMatch(cancel,/state_version=state_version\+1/);
});
