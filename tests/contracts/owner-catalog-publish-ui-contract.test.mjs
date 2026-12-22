import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("Owner pricing workspace exposes an explicit tenant catalog publishing flow", () => {
  for (const token of [
    'id="ownerCatalogPublishForm"',
    'id="ownerCatalogTenant"',
    'id="ownerCatalogVersion"',
    'id="ownerCatalogBranches"',
    'id="ownerCatalogProducts"',
    'id="publishOwnerCatalog"',
    "erp-publish-tenant-product-catalog",
  ]) assert.ok(html.includes(token), "missing Owner catalog UI token: " + token);
});

test("catalog UI only offers active online-enabled non-QA branches and active non-QA products", () => {
  assert.match(html, /ownerCatalogBranches\.filter\(b=>b\.tenant_id===tenantId&&b\.status==='active'&&b\.accepts_online_orders===true/);
  assert.match(html, /ownerCatalogProducts=\(productData\.products\|\|\[\]\)\.filter\(p=>!\/\^qa-\/i\.test/);
  assert.match(html, /ownerCatalogProducts\.filter\(p=>p\.is_active===true\)\.map/);
  assert.match(html, /renderOwnerProductList\(\)/);
  assert.match(html, /branchIds\.length/);
  assert.match(html, /selectedProducts\.length/);
  assert.match(edge, /publishableBranches\.some/);
  assert.match(edge, /accepts_online_orders!==true/);
});

test("catalog mapping requires per-product evidence before publishing", () => {
  assert.match(html, /data-owner-catalog-evidence/);
  assert.match(html, /evidence\.length<8/);
  assert.match(html, /mapping_evidence|evidence_reference/);
  assert.match(html, /catalog_version:version/);
  assert.match(edge, /owner_approved_explicit/);
});

test("catalog publication remains Platform Owner-only and server-authorized", () => {
  const action = edge.slice(
    edge.indexOf('if (action === "erp-publish-tenant-product-catalog")'),
    edge.indexOf('if (action === "erp-map-tenant-recipe-scope")')
  );
  assert.match(action, /if \(!isPlatformOwner\)/);
  assert.match(action, /publishableProducts\.some/);
  assert.match(action, /publish_product_catalog/);
  assert.match(action, /p_branch_ids:branchIds/);
});

test("price policy dropdown does not present legacy base product prices as resolved customer prices", () => {
  assert.match(html, /fillSelect\('customerPriceProduct',customerPriceProducts,'id',p=>p\.name,'Pilih produk aktif'\)/);
  assert.doesNotMatch(html, /fillSelect\('customerPriceProduct',products,'id',p=>p\.name\+' · '\+money\(p\.unit_price_idr\)/);
});

test("Owner can map active products into the reseller catalog without publishing public branches", () => {
  assert.match(html, /id="mapResellerCatalog"/);
  assert.match(html, /erp-map-reseller-order-catalog/);
  assert.match(html, /tenant\?\.slug!=='dlice-default'/);
  assert.match(html, /evidence_reference:evidence/);
  assert.match(html, /public_branch_capacity_created|Branch capacity publik tidak dibuat/);
  assert.match(edge, /dlice_map_reseller_order_catalog_atomic/);
  assert.match(edge, /public_branch_capacity_created:\s*false/);
});

test("Owner pricing UI supports central, regional and branch scopes with reseller central-only behavior", () => {
  for (const token of [
    'id="customerPriceScope"',
    'value="central"',
    'value="regional"',
    'value="branch"',
    'id="customerPriceRegion"',
    'id="customerPriceBranch"',
    'id="customerPriceScopeHint"',
  ]) assert.ok(html.includes(token), "missing price scope UI token: " + token);
  assert.match(html, /customerType==='reseller'\?'central':\$\('customerPriceScope'\)\.value/);
  assert.match(html, /Regional\/cabang tidak digunakan oleh resolver order reseller/);
  assert.match(edge, /customerType === "reseller" && scope !== "central"/);
  assert.match(edge, /admin-list-price-scopes/);
});
