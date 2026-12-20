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
  area_manager:['d263dc19-9370-4cfd-b0a2-8887921c38f1','Area Manager','Operations','Mengawasi 5–10 cabang, audit stok dan layanan, menindaklanjuti KPI dan masalah cabang; hanya cabang yang ditugaskan.',['reports','orders','inventory','pos']],
  branch_manager:['81c829ec-8f42-437e-9b55-7cb5c3ce3ca4','Branch Manager','Branch Operations','Memimpin satu cabang, membuka/menutup operasional, menyetujui penyesuaian stok dan biaya sesuai batas, menyelesaikan keluhan dan rekonsiliasi kas.',['orders','catalog','inventory','procurement','pos','reports','staff']],
  cashier:['8b537e68-5b3e-4072-9ce0-c482286ea531','Cashier / POS','Sales','Mencatat penjualan POS, menerima metode pembayaran yang disetujui, mencetak/menampilkan struk, menjaga kas, dan melakukan tutup shift.',['pos']],
  customer_service:['d3f95e21-ec8e-4ab9-b87b-f01bcdc6e9c9','Customer Service','Customer Experience','Menangani pertanyaan, status order, komplain, refund request, dan tindak lanjut pelanggan dengan log yang dapat diaudit.',['orders','reports']],
  delivery_coordinator:['d8016401-5795-47ca-94ae-2c25c53f4722','Delivery Coordinator','Fulfilment','Mengatur kurir dan rute, bukti serah terima, kegagalan pengantaran, dan status pesanan delivery.',['orders','reports']],
  finance_clerk:['6c727e47-3831-4f0d-ba44-680e78f914bf','Finance Admin','Finance','Memeriksa bukti pembayaran, mencatat biaya, mengumpulkan dokumen dan menyiapkan rekonsiliasi; tidak menyetujui transaksi sendiri.',['finance','reports']],
  finance_controller:['cc6510b2-6e49-4f17-b17e-742339fc2708','Finance Controller','Finance','Merekonsiliasi penjualan, bank, biaya dan kas antar cabang; meninjau pengecualian dan menyiapkan laporan periodik.',['finance','reports','audit']],
  head_ops:['e80f841f-a7d5-4b88-82fe-a7dd21b53033','Head of Operations','Operations','Memantau SLA pesanan, kapasitas produksi, kualitas, kepatuhan SOP, dan kinerja 150 cabang; melakukan eskalasi dan pembinaan manajer cabang.',['branches','reports','orders','inventory','procurement','pos','audit']],
  hr_manager:['2e77dc07-004d-4006-8f47-fdedeac93126','HR / People Operations','People','Mengelola struktur jabatan, onboarding, pelatihan, penjadwalan tenaga kerja, dan evaluasi performa; tidak dapat menyetujui payroll sendiri.',['hr','staff','reports']],
  internal_auditor:['ae88d493-f07d-419a-8172-c5affa18ba83','Internal Auditor','Governance','Melakukan pemeriksaan read-only terhadap jejak audit, transaksi, stok, biaya, dan pemisahan tugas; tidak mengubah transaksi yang diaudit.',['audit','reports']],
  inventory_controller:['a59c1f22-aacb-43dc-9a35-ca2c051ee59d','Inventory Controller','Supply Chain','Menerima dan menghitung stok, mencatat pergerakan, stock opname, minimum stock, kedaluwarsa dan selisih.',['inventory','reports']],
  kitchen_staff:['06d68e7e-ce0c-4658-bf7a-a54c19c72f2f','Kitchen / Production Crew','Production','Menyiapkan produk sesuai SOP, mencatat hasil dan waste, menjaga kebersihan dan keselamatan pangan.',['orders','inventory']],
  kitchen_lead:['eeea66d8-94c4-476d-ae56-cba24cc50080','Kitchen / Production Lead','Production','Mengatur batch produksi, resep dan standar mutu, prioritas order, hasil produksi, waste, serta kebutuhan bahan baku.',['orders','inventory','reports']],
  marketing:['07a7efd1-0e6e-452f-8719-79b6dc182145','Marketing & CRM','Growth','Mengelola promosi, kalender kampanye, analisis funnel agregat, dan eksperimen peningkatan konversi tanpa mengakses data finansial sensitif.',['reports','catalog']],
  owner:['5655a19d-7463-4389-a674-08043ef77e1b','Owner / Direktur','Leadership','Menetapkan strategi, mengawasi KPI seluruh cabang, menyetujui kebijakan harga, anggaran, akses, dan keputusan risiko. Tidak menjalankan transaksi rutin sebagai default.',['branches','staff','settings','reports','finance','orders','catalog','inventory','procurement','pos','audit','hr']],
  procurement_officer:['9ea68386-53c1-4304-8f01-ac4c09534e7b','Procurement / Purchasing','Supply Chain','Mengelola vendor, permintaan pembelian, purchase order, perbandingan harga, penerimaan barang dan dokumen vendor.',['procurement','inventory','reports']],
  shift_lead:['038c6cb8-ca3e-4bd8-82a0-bbd9f09379db','Shift Leader','Branch Operations','Memimpin shift, serah terima kas, memeriksa kesiapan produksi, kualitas, kebersihan, dan penyelesaian pesanan.',['orders','inventory','pos','reports']]
 };
 for(const position of ERP_PREVIEW_POSITIONS){
  assert.deepEqual([position.id,position.label,position.department,position.description,position.permissions],canonical[position.code],position.code+' must match canonical HR ID, title, department, job description and default_permissions');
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
test('Landing, Login, and ERP remain separate linked surfaces',async()=>{
 const landing=await readFile(new URL('../../index.html',import.meta.url),'utf8');
 const login=await readFile(new URL('../../login.html',import.meta.url),'utf8');
 const erp=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.ok(landing.includes('href="login.html"'));
 assert.ok(!landing.includes('href="erp.html"'));
 assert.ok(login.includes('href="index.html"'));
 assert.ok(login.includes('href="erp.html"'));
 assert.ok(login.includes('AUTH BELUM DIAKTIFKAN'));
 assert.ok(!/type="password"|type="email"/.test(login));
 assert.ok(erp.includes('id="previewSwitcher"'));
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
 assert.ok(html.includes("picker.innerHTML=positionGroups.map"));
 assert.ok(html.includes("ERP_PREVIEW_POSITIONS.filter(p=>p.department===department)"));
 assert.ok(html.includes("if(ERP_PREVIEW_ONLY)return (profile?.previewWorkspaces||[]).includes(item[0])"));
 assert.match(html,/id="previewWorkspacePanel"/);
 assert.doesNotMatch(html,/createClient\s*\(/);
 assert.doesNotMatch(html,/supabase\.auth\.getSession/);
});
test('preview workspace catalog explicitly disclaims authorization semantics',async()=>{
 const html=await readFile(new URL('../../src/erp-workspace-preview.mjs',import.meta.url),'utf8');
 assert.match(html,/Never use this module for production authorization/);
});

test('preview sidebar does not imply operational changes are audited or persisted',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/<p id="workspaceFootnote" class="footnote">/);
 assert.match(html,/\$\('workspaceFootnote'\)\.textContent='Preview UI\/UX saja\. Tidak ada perubahan data atau transaksi yang disimpan\.'/);
 assert.doesNotMatch(html,/Perubahan data dicatat melalui layanan operasional/);
});

test('preview hides live operational chrome so workspace review stays fixture-only',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.ok(html.includes('.erp-preview-mode .heading,.erp-preview-mode .branchbar,.erp-preview-mode #notice{display:none!important}'));
 assert.ok(html.includes("document.documentElement.classList.add('erp-preview-mode')"));
 assert.ok(html.includes("document.querySelectorAll('#app button:not([data-view]),#app input,#app select,#app textarea')"));
});


test('all 21 preview workspaces are reachable from at least one of the 17 position fixtures',()=>{
 const reachable=new Set(ERP_PREVIEW_POSITIONS.flatMap(position=>position.workspaces));
 const expected=['dashboard','fulfillment','production','pos','inventory','purchasing','finance','branches','operations','reports','crm','hr','delivery','franchise','bi','pricing','catalog','resellerOrders','saas','executive','purchaseApproval'];
 assert.deepEqual([...reachable].sort(),[...expected].sort());
 for(const position of ERP_PREVIEW_POSITIONS){
  assert.ok(position.workspaces.includes('dashboard'),position.code+' must have a stable workspace landing route');
  assert.ok(position.workspaces.every(key=>Object.hasOwn(ERP_PREVIEW_WORKSPACES,key)),position.code+' must only expose defined preview content');
 }
});

test('preview selector and workspace renderer remain fixture-only and fail closed for unknown positions',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 const preview=await readFile(new URL('../../src/erp-workspace-preview.mjs',import.meta.url),'utf8');
 assert.match(html,/function selectPreviewPosition\(code\)/);
 assert.match(html,/getPreviewPosition\(code\)/);
 assert.match(html,/const selected=getPreviewPosition\(code\);if\(!selected\)return;/);
 assert.match(html,/renderPreviewWorkspace\(view\)/);
 assert.match(html,/ERP_PREVIEW_WORKSPACES\[view\]/);
 assert.match(html,/document\.querySelectorAll\('#app button:not\(\[data-view\]\),#app input,#app select,#app textarea'\)/);
 assert.match(preview,/Never use this module for production authorization/);
});

test('all 21 workspaces provide three differentiated jobdesk panels for responsive preview',()=>{
 const keys=Object.keys(ERP_PREVIEW_WORKSPACES);
 assert.equal(keys.length,21);
 for(const key of keys){
  const sections=ERP_PREVIEW_WORKSPACES[key].sections;
  assert.ok(Array.isArray(sections)&&sections.length===3,key+' must define three workspace-specific panels');
  for(const section of sections){
   assert.equal(section.length,8,key+' panel must define title, process, description, two metric pairs and context');
   assert.ok(section.every(value=>typeof value==='string'&&value.length>0),key+' panel content must be complete');
  }
 }
});
test('workspace renderer presents differentiated cards without enabling operational controls',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/data\.sections\|\|\[\]/);
 assert.match(html,/preview-section-grid/);
 assert.match(html,/preview-section-stats/);
 assert.match(html,/Tidak ada Auth, API operasional, data tenant\/cabang nyata/);
 assert.match(html,/document\.querySelectorAll\('#app button:not\(\[data-view\]\),#app input,#app select,#app textarea'\)/);
});

test('preview position selector groups all canonical positions by HR department',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/const positionGroups=\[\.\.\.new Set\(ERP_PREVIEW_POSITIONS\.map\(p=>p\.department\)\)\]/);
 assert.match(html,/ERP_PREVIEW_POSITIONS\.filter\(p=>p\.department===department\)/);
 assert.match(html,/<optgroup label=/);
 assert.equal(new Set(ERP_PREVIEW_POSITIONS.map(p=>p.code)).size,17);
});


test('temporary position switcher is keyboard-accessible, announced, and explicitly not authentication',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/<div id="previewSwitcher" class="preview-switcher" role="group" aria-label="Gerbang preview workspace sementara, bukan autentikasi">/);
 assert.match(html,/<select id="previewPosition" aria-label="Pilih job position untuk preview workspace">/);
 assert.match(html,/<span id="who" class="who" aria-live="polite" aria-atomic="true"><\/span>/);
 assert.match(html,/picker\.addEventListener\('change',\(\)=>selectPreviewPosition\(picker\.value\)\)/);
 assert.match(html,/\.preview-switcher:focus-within select\{outline:3px solid var\(--rose\);outline-offset:2px\}/);
});

test('preview selector and workspace cards have explicit desktop, tablet, and mobile layout breakpoints',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/@media\(max-width:1050px\)\{\.preview-section-grid\{grid-template-columns:repeat\(2,minmax\(0,1fr\)\)\}\}/);
 assert.match(html,/@media\(max-width:520px\)\{\.preview-section-grid\{grid-template-columns:1fr\}/);
 assert.ok(html.includes('.preview-switcher{order:3;flex:1 1 100%;max-width:none'));
 assert.match(html,/\.preview-section-card\{min-width:0/);
 assert.match(html,/\.preview-metric\{min-width:0/);
 assert.match(html,/\.preview-section-stats b\{[^}]*overflow-wrap:anywhere/);
});


test('ERP shell layout prevents overlap and horizontal page overflow on desktop, tablet, and narrow mobile',async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 for(const rule of [
  'html,body{max-width:100%;min-width:320px}',
  '.app{grid-template-columns:minmax(184px,230px) minmax(0,1fr)',
  '.sidebar{align-self:start;max-height:calc(100dvh - 112px);overflow:auto',
  '.tablewrap{width:100%;overflow-x:auto',
  '@media(max-width:1050px)',
  '@media(max-width:760px)',
  '@media(max-width:480px)',
  '@media(max-width:360px)',
  '.topin{display:flex;flex-wrap:wrap',
  '.mobilebar{position:relative;top:auto'
 ]) assert.ok(html.includes(rule),'missing responsive layout safeguard: '+rule);
});
