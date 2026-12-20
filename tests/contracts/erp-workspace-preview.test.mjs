import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { ERP_PREVIEW_POSITIONS, getPreviewPosition, getPreviewUiPermissions } from '../../src/erp-workspace-preview.mjs';
import { ERP_PREVIEW_WORKSPACES } from '../../src/erp-workspace-preview-content.mjs';

test('preview positions exactly mirror the 17 active canonical Staging HR positions',()=>{
 const expected=['branch_manager','shift_lead','customer_service','finance_clerk','finance_controller','delivery_coordinator','internal_auditor','marketing','owner','area_manager','head_ops','hr_manager','kitchen_staff','kitchen_lead','cashier','inventory_controller','procurement_officer'];
 assert.equal(ERP_PREVIEW_POSITIONS.length,17);
 assert.deepEqual(new Set(ERP_PREVIEW_POSITIONS.map(p=>p.code)),new Set(expected));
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
 assert.match(html,/<a href="index.html" class="brand"[^>]*>D’Lice[\\s\\S]*?<div id="previewSwitcher"/);
 assert.match(html,/picker\\.innerHTML=ERP_PREVIEW_POSITIONS\\.map/);
 assert.match(html,/if\\(ERP_PREVIEW_ONLY\\)return \\(profile\\?\\.previewWorkspaces\\|\\|\\[\\]\\)\\.includes\\(item\\[0\\]\\)/);
 assert.match(html,/id="previewWorkspacePanel"/);
 assert.doesNotMatch(html,/createClient\s*\(/);
 assert.doesNotMatch(html,/supabase\.auth\.getSession/);
});
test('preview workspace catalog explicitly disclaims authorization semantics',async()=>{
 const html=await readFile(new URL('../../src/erp-workspace-preview.mjs',import.meta.url),'utf8');
 assert.match(html,/Never use this module for production authorization/);
});
