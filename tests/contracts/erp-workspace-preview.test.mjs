import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { ERP_PREVIEW_POSITIONS, getPreviewPosition, getPreviewUiPermissions } from '../../src/erp-workspace-preview.mjs';
import { ERP_PREVIEW_WORKSPACES } from '../../src/erp-workspace-preview-content.mjs';

test('preview positions exactly mirror the 17 active canonical Staging HR positions',()=>{
 const expected=['branch_manager','shift_lead','customer_service','finance_clerk','finance_controller','delivery_coordinator','internal_auditor','marketing','owner','area_manager','head_ops','hr_manager','kitchen_staff','kitchen_lead','cashier','inventory_controller','procurement_officer'];
 assert.equal(ERP_PREVIEW_POSITIONS.length,17);
 assert.deepEqual(new Set(ERP_PREVIEW_POSITIONS.map(p=>p.code)),new Set(expected));
 const canonical={
  branch_manager:['81c829ec-8f42-437e-9b55-7cb5c3ce3ca4',['orders','catalog','inventory','procurement','pos','reports','staff']],
  shift_lead:['038c6cb8-ca3e-4bd8-82a0-bbd9f09379db',['orders','inventory','pos','reports']],
  customer_service:['d3f95e21-ec8e-4ab9-b87b-f01bcdc6e9c9',['orders','reports']],
  finance_clerk:['6c727e47-3831-4f0d-ba44-680e78f914bf',['finance','reports']],
  finance_controller:['cc6510b2-6e49-4f17-b17e-742339fc2708',['finance','reports','audit']],
  delivery_coordinator:['d8016401-5795-47ca-94ae-2c25c53f4722',['orders','reports']],
  internal_auditor:['ae88d493-f07d-419a-8172-c5affa18ba83',['audit','reports']],
  marketing:['07a7efd1-0e6e-452f-8719-79b6dc182145',['reports','catalog']],
  owner:['5655a19d-7463-4389-a674-08043ef77e1b',['branches','staff','settings','reports','finance','orders','catalog','inventory','procurement','pos','audit','hr']],
  area_manager:['d263dc19-9370-4cfd-b0a2-8887921c38f1',['reports','orders','inventory','pos']],
  head_ops:['e80f841f-a7d5-4b88-82fe-a7dd21b53033',['branches','reports','orders','inventory','procurement','pos','audit']],
  hr_manager:['2e77dc07-004d-4006-8f47-fdedeac93126',['hr','staff','reports']],
  kitchen_staff:['06d68e7e-ce0c-4658-bf7a-a54c19c72f2f',['orders','inventory']],
  kitchen_lead:['eeea66d8-94c4-476d-ae56-cba24cc50080',['orders','inventory','reports']],
  cashier:['8b537e68-5b3e-4072-9ce0-c482286ea531',['pos']],
  inventory_controller:['a59c1f22-aacb-43dc-9a35-ca2c051ee59d',['inventory','reports']],
  procurement_officer:['9ea68386-53c1-4304-8f01-ac4c09534e7b',['procurement','inventory','reports']]
 };
 for(const position of ERP_PREVIEW_POSITIONS){
  assert.deepEqual([position.id,position.permissions],canonical[position.code],position.code+' must match canonical HR id and default_permissions');
 }
 assert.equal(new Set(ERP_PREVIEW_POSITIONS.map(p=>p.id)).size,17);
 assert.ok(ERP_PREVIEW_POSITIONS.every(p=>p.label&&p.group&&p.department&&p.description&&Array.isArray(p.permissions)&&p.active===true));
});
test('each canonical job position has explicit jobdesk workspace routes',()=>{
 assert.ok(ERP_PREVIEW_POSITIONS.every(p=>Array.isArray(p.workspaces)&&p.workspaces.length>0));
 assert.ok(ERP_PREVIEW_POSITIONS.every(p=>p.workspaces.every(key=>ERP_PREVIEW_WORKSPACES[key])));
 assert.deepEqual(getPreviewPosition('cashier').workspaces,['dashboard','pos']);
 assert.ok(getPreviewPosition('owner').workspaces.includes('pricing'));
 assert.ok(!getPreviewPosition('finance_clerk').workspaces.includes('pricing'));
});
test('every ERP workspace has synthetic preview metrics and table rows',()=>{
 const required=['dashboard','fulfillment','production','pos','inventory','purchasing','finance','branches','operations','reports','crm','hr','delivery','franchise','bi','pricing','catalog','resellerOrders','saas','executive','purchaseApproval'];
 for(const key of required){
  const fixture=ERP_PREVIEW_WORKSPACES[key];
  assert.ok(fixture, key+' fixture missing');
  assert.ok(fixture.title&&fixture.description&&fixture.metrics.length>=3&&fixture.rows.length>=2,key+' fixture incomplete');
 }
});
test('all position workspace routes resolve to visible ERP navigation entries',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 const navStart=html.indexOf('const navItems=['),navEnd=html.indexOf('];',navStart);
 const nav=html.slice(navStart,navEnd);
 const routeKeys=new Set([...nav.matchAll(/\['([A-Za-z0-9]+)'/g)].map(m=>m[1]));
 routeKeys.add('purchaseApproval');
 for(const position of ERP_PREVIEW_POSITIONS){
  for(const key of position.workspaces)assert.ok(routeKeys.has(key),position.code+' route '+key+' must exist in ERP navigation');
  assert.equal(new Set(position.workspaces).size,position.workspaces.length,position.code+' must not contain duplicate routes');
 }
});
test('preview selector is responsive, keyboard-visible, and remains outside disabled operational controls',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.ok(html.includes('.preview-switcher select{width:100%;min-width:0;min-height:44px'));
 assert.ok(html.includes('.preview-switcher:focus-within select{outline:3px'));
 assert.ok(html.includes('.preview-switcher{order:3;flex:1 1 100%;max-width:none'));
 assert.ok(html.includes('.preview-switcher label{min-width:92px;font-size:9px'));
 assert.ok(html.indexOf('id="previewSwitcher"')<html.indexOf('id="app"'));
 assert.ok(html.includes("picker.addEventListener('change',()=>selectPreviewPosition(picker.value))"));
});
test('preview position permission helpers preserve canonical permissions and fail closed',()=>{
 const cashier=getPreviewPosition('cashier');
 assert.deepEqual(cashier.permissions,['pos']);
 assert.ok(getPreviewUiPermissions(cashier).includes('pos'));
 assert.equal(getPreviewPosition('unknown-position'),null);
});
test('ERP preview does not initialize Auth client and operational API calls are blocked',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/const ERP_PREVIEW_ONLY=true/);
 assert.match(html,/if\(ERP_PREVIEW_ONLY\)throw new Error\('Mode pratinjau/);
 assert.match(html,/id="previewPosition"/);
 assert.match(html,/id="previewSwitcher"/);
 assert.ok(html.indexOf('<a href="index.html" class="brand"')<html.indexOf('<div id="previewSwitcher"'));
 assert.ok(html.includes("picker.innerHTML=ERP_PREVIEW_POSITIONS.map"));
 assert.ok(html.includes("if(ERP_PREVIEW_ONLY)return (profile?.previewWorkspaces||[]).includes(item[0])"));
 assert.match(html,/id="previewWorkspacePanel"/);
 assert.doesNotMatch(html,/createClient\s*\(/);
 assert.doesNotMatch(html,/supabase\.auth\.getSession/);
});
test('preview workspace catalog explicitly disclaims authorization semantics',async()=>{
 const html=await readFile(new URL('../../src/erp-workspace-preview.mjs',import.meta.url),'utf8');
 assert.match(html,/Never use this module for production authorization/);
});
