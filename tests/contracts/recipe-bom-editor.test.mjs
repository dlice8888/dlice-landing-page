import test from "node:test";import assert from "node:assert/strict";import {readFileSync} from "node:fs";import {saveRecipeBom} from "../../src/recipe-bom-editor.mjs";
const input={tenantId:"t1",branchId:"b1",actorId:"u1",recipeId:"r1",version:2,expectedVersion:1,lines:[{inventoryItemId:"i1",quantity:2,unit:"g"}]};
test("saves a draft BOM version with explicit components",async()=>{const r=await saveRecipeBom(input,{saveRecipeBomAtomically:async x=>({recipeId:x.recipeId,version:x.version,status:"draft"})});assert.equal(r.version,2);});
test("rejects cyclic/ambiguous component representation and invalid quantity",async()=>{await assert.rejects(saveRecipeBom({...input,lines:[{inventoryItemId:"i1",childRecipeId:"r2",quantity:1,unit:"g"}]},{}),{code:"RECIPE_BOM_COMPONENT_INVALID"});await assert.rejects(saveRecipeBom({...input,lines:[{inventoryItemId:"i1",quantity:0,unit:"g"}]},{}),{code:"RECIPE_BOM_QUANTITY_INVALID"});});

test("requires sequential BOM version, unit and bounded positions",async()=>{await assert.rejects(saveRecipeBom({...input,version:3},{}),{code:"RECIPE_BOM_PAYLOAD_INVALID"});await assert.rejects(saveRecipeBom({...input,lines:[{inventoryItemId:"i1",quantity:1}]},{}),{code:"RECIPE_BOM_INPUT_REQUIRED"});await assert.rejects(saveRecipeBom({...input,lines:[{inventoryItemId:"i1",quantity:1,unit:"g",position:-1}]},{}),{code:"RECIPE_BOM_POSITION_INVALID"});});

test("Menu/Recipe SQL foundation uses tenant-composite BOM and inventory scope",()=>{
 const sql=readFileSync("docs/implementation/sql/MENU_RECIPE_WORKFLOWS_DRAFT.sql","utf8");
 assert.match(sql,/foreign key\(tenant_id,recipe_id\) references public\.tenant_recipe_scopes\(tenant_id,recipe_id\)/i);
 assert.match(sql,/foreign key\(tenant_id,inventory_item_id\) references public\.tenant_inventory_catalog\(tenant_id,inventory_item_id\)/i);
 assert.match(sql,/foreign key\(tenant_id,child_recipe_id\) references public\.tenant_recipe_scopes\(tenant_id,recipe_id\)/i);
 assert.match(sql,/recipe_bom_one_active_version_uidx/);
 assert.match(sql,/RECIPE_BOM_CYCLE_DETECTED/);
 assert.match(sql,/RECIPE_BOM_STALE_VERSION/);
 assert.match(sql,/revoke update,delete on public\.recipe_bom_lines from service_role/i);
 assert.match(sql,/revoke all on function public\.save_recipe_bom\(uuid,uuid,uuid,uuid,integer,jsonb,integer\) from public,anon,authenticated/i);
 assert.match(sql,/grant execute on function public\.save_recipe_bom\(uuid,uuid,uuid,uuid,integer,jsonb,integer\) to service_role/i);
});
