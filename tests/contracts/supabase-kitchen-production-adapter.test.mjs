import test from "node:test";import {readFileSync} from "node:fs";import assert from "node:assert/strict";import {createSupabaseKitchenProductionAdapter} from "../../src/supabase-kitchen-production-adapter.mjs";
function fake(){const calls=[];return {calls,client:{rpc:async(name,args)=>{calls.push({name,args});return {data:{ok:true},error:null};}}};}
test("KDS board, dispatch, SLA and lifecycle map to server RPCs",async()=>{const f=fake(),a=createSupabaseKitchenProductionAdapter(f.client);await a.listKitchenStationBoardReadOnly({tenantId:"t1",branchId:"b1",actorId:"u1"});await a.dispatchKitchenTicketAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",sourceType:"pos_sale",sourceId:"s1",idempotencyKey:"kds-key"});await a.evaluateKitchenPrepSlaAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",limit:50});await a.transitionKitchenTicketAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",ticketId:"k1",stationId:"st1",nextStatus:"preparing",expectedVersion:1,idempotencyKey:"kds-state"});assert.deepEqual(f.calls.map(x=>x.name),["list_kitchen_station_board","dispatch_kitchen_ticket_atomic","evaluate_kitchen_prep_sla_atomic","transition_kitchen_ticket_scoped"]);});
test("recipe and production operations map to atomic RPCs",async()=>{const f=fake(),a=createSupabaseKitchenProductionAdapter(f.client);await a.calculateRecipeYieldCostAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",recipeId:"r1",recipeVersion:1,effectiveDate:"2026-11-28",desiredGoodQuantity:5,wasteTolerancePercent:2});await a.createProductionPrepPlanAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",serviceDate:"2026-11-28",shiftId:"sh1",demandReference:"d1",items:[],idempotencyKey:"prep-key"});await a.completeProductionBatchAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",batchId:"pb1",actualGoodQuantity:5,wasteQuantity:0,actualConsumptions:[]});await a.reconcileProductionBatchReadOnly({tenantId:"t1",branchId:"b1",batchId:"pb1"});await a.routeProductionModeAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",productId:"p1",quantity:1,idempotencyKey:"mode-key"});assert.deepEqual(f.calls.map(x=>x.name),["calculate_recipe_yield_cost","create_production_prep_plan","complete_production_batch_scoped","reconcile_production_batch_ledger","route_production_mode"]);});
test("adapter fails closed and preserves SQL errors",async()=>{assert.throws(()=>createSupabaseKitchenProductionAdapter({}),{code:"KITCHEN_RPC_CLIENT_REQUIRED"});const a=createSupabaseKitchenProductionAdapter({rpc:async()=>({data:null,error:{message:"scope denied",code:"42501"}})});await assert.rejects(a.listKitchenStationBoardReadOnly({tenantId:"t1",branchId:"b1",actorId:"u1"}),{code:"42501"});});

test("tenant recipe scope is a composite catalog-to-recipe relation",()=>{const menu=readFileSync("supabase/migrations/20261129104916_20261129050000_menu_recipe_workflows.sql","utf8");const prep=readFileSync("supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql","utf8");assert.ok(menu.includes("foreign key(recipe_id,product_id) references public.recipes(id,product_id)"));assert.ok(menu.includes("foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id)"));assert.ok(prep.includes("ts.product_id=r.product_id"));assert.ok(prep.includes("tpc.is_active"));assert.ok(!prep.includes("create table if not exists public.tenant_recipe_scopes"));});

test("Kitchen costing and prep reservations consume tenant-scoped BOM rather than global recipe ingredients",()=>{
 const kitchen=readFileSync("supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql","utf8");
 const prep=readFileSync("supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql","utf8");
 const costing=kitchen.slice(kitchen.indexOf("create or replace function public.calculate_recipe_yield_cost"),kitchen.indexOf("create or replace function public.complete_production_batch_scoped"));
 const plan=prep.slice(prep.indexOf("create or replace function public.create_production_prep_plan"),prep.indexOf("create or replace function public.record_production_batch_output"));
 assert.match(costing,/public\.recipe_bom_versions/);
 assert.match(costing,/public\.recipe_bom_lines/);
 assert.match(costing,/p_effective_date date/);
 assert.ok(costing.includes("bv.effective_from<=p_effective_date"));
 assert.match(costing,/RECIPE_BOM_DEPTH_LIMIT_EXCEEDED/);
 assert.match(costing,/RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE/);
 assert.doesNotMatch(costing,/public\.recipe_ingredients/);
 assert.match(plan,/public\.recipe_bom_versions/);
 assert.match(plan,/public\.recipe_bom_lines/);
 assert.match(plan,/RECIPE_BOM_DEPTH_LIMIT_EXCEEDED/);
 assert.match(plan,/RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE/);
 assert.doesNotMatch(plan,/public\.recipe_ingredients/);
 assert.match(plan,/PREP_PLAN_IDEMPOTENCY_PAYLOAD_MISMATCH/);
 assert.match(kitchen,/foreign key\(tenant_id,recipe_id,bom_version\) references public\.recipe_bom_versions/);
 assert.match(kitchen,/foreign key\(tenant_id,inventory_item_id\) references public\.tenant_inventory_catalog/);
});

test("KDS and production routing fail closed for products outside tenant catalog",()=>{
 const kitchen=readFileSync("supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql","utf8");
 const prep=readFileSync("supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql","utf8");
 assert.match(kitchen,/KDS_PRODUCT_NOT_IN_TENANT_CATALOG/);
 assert.match(prep,/PRODUCTION_PRODUCT_NOT_IN_TENANT_CATALOG/);
 assert.match(prep,/PRODUCTION_OUTPUT_PRODUCT_NOT_IN_TENANT_CATALOG/);
});
