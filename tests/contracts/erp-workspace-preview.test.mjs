import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { ERP_PREVIEW_POSITIONS, getPreviewPosition } from '../../src/erp-workspace-preview.mjs';

test('ERP preview catalog defines 17 distinct job positions',()=>{
 assert.equal(ERP_PREVIEW_POSITIONS.length,17);
 assert.equal(new Set(ERP_PREVIEW_POSITIONS.map(p=>p.id)).size,17);
 assert.ok(ERP_PREVIEW_POSITIONS.every(p=>p.label&&p.group&&Array.isArray(p.permissions)));
});
test('preview position lookup safely falls back to Tenant Owner preview',()=>{
 assert.equal(getPreviewPosition('cashier').id,'cashier');
 assert.equal(getPreviewPosition('unknown-position').id,'tenant_owner');
});
test('ERP preview is UI-only and blocks operational API requests',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/const ERP_PREVIEW_ONLY=true/);
 assert.match(html,/if\(ERP_PREVIEW_ONLY\)throw new Error\('Mode pratinjau/);
 assert.match(html,/id="previewPosition"/);
 assert.match(html,/el\.id!=='previewPosition'/);
});
test('preview catalog explicitly disclaims authorization semantics',async()=>{
 const html=await readFile(new URL('../../src/erp-workspace-preview.mjs',import.meta.url),'utf8');
 assert.match(html,/NOT authorization policy/);
});
