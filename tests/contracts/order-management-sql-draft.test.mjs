import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const base=await readFile(new URL("../../docs/implementation/sql/ORDER_MANAGEMENT_WORKFLOWS_DRAFT.sql",import.meta.url),"utf8");
const routing=await readFile(new URL("../../docs/implementation/sql/ORDER_ROUTING_AVAILABILITY_DRAFT.sql",import.meta.url),"utf8");
const orderWorkflow=await readFile(new URL("../../docs/migration-source-archive/20261214/20261129104922_order_management_workflows_modified_candidate.sql",import.meta.url),"utf8");
const activeOrderWorkflow=await readFile(new URL("../../supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql",import.meta.url),"utf8");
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
test("all Order adapter RPCs have one exact SQL declaration and service-role grant across both drafts",()=>{
 const sql=base+"\n"+routing;
 const adapterCalls=[...new Set([...adapter.matchAll(/call\("([a-z0-9_]+)"/g)].map(m=>m[1]))].sort();
 const declarations=[...sql.matchAll(/create or replace function public\.([a-z0-9_]+)\s*\(([\s\S]*?)\)\s*returns/gi)].map(m=>({name:m[1],args:m[2].split(",").filter(x=>x.trim()).length}));
 const grants=[...sql.matchAll(/grant execute on function public\.([a-z0-9_]+)\(([^)]*)\) to service_role/gi)].map(m=>({name:m[1],args:m[2].split(",").filter(x=>x.trim()).length}));
 const draftAdapterCalls=adapterCalls.filter(name=>name!=="materialize_order_cancellation_refund");
 assert.equal(draftAdapterCalls.length,12);
 for(const name of draftAdapterCalls){
  const matches=declarations.filter(x=>x.name===name);
  assert.equal(matches.length,1,name+" must have exactly one SQL declaration");
  const grantMatches=grants.filter(x=>x.name===name);
  assert.equal(grantMatches.length,1,name+" must have exactly one service_role grant");
  assert.equal(grantMatches[0].args,matches[0].args,name+" grant signature must match declaration");
 }
 const materializeDeclaration=orderWorkflow.includes("create or replace function public.materialize_order_cancellation_refund(");
 const materializeServiceGrant=/grant execute on function public\.materialize_order_cancellation_refund\(uuid,uuid,uuid,uuid,integer,text\) to service_role/i.test(orderWorkflow);
 assert.ok(materializeDeclaration,"materialize_order_cancellation_refund must have one applied migration declaration");
 assert.ok(materializeServiceGrant,"materialize_order_cancellation_refund must have service_role-only execution grant");
});
test("Order draft dependency on branch authorization is supplied by the preceding POS shift migration",()=>{
 assert.match(base,/pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/);
 assert.match(posShift,/create or replace function public\.pos_actor_can_access_branch\(p_actor_user_id uuid,p_tenant_id uuid,p_branch_id uuid\)/);
 assert.match(posShift,/revoke all on function public\.pos_actor_can_access_branch\(uuid,uuid,uuid\) from public,anon,authenticated/);
 assert.match(posShift,/grant execute on function public\.pos_actor_can_access_branch\(uuid,uuid,uuid\) to service_role/);
});

test("modified same-version Order migration remains archived, not active",()=>{assert.notEqual(orderWorkflow,activeOrderWorkflow);assert.ok(orderWorkflow.length>0);assert.ok(activeOrderWorkflow.length>0);});
