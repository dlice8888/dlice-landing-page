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
    'id="ownerCatalogBranchChoices"',
    'id="ownerCatalogProductChoices"',
    'id="publishOwnerCatalog"',
    "erp-publish-tenant-product-catalog",
  ]) assert.ok(html.includes(token), "missing Owner catalog UI token: " + token);
});

test("catalog UI only offers active branches and active products", () => {
  assert.match(html, /branches\.filter\(b=>b\.tenant_id===tenantId&&b\.status==='active'\)/);
  assert.match(html, /products\.filter\(p=>p\.is_active===true\)/);
  assert.match(html, /branchIds\.length/);
  assert.match(html, /selectedIds\.length/);
});

test("catalog mapping requires per-product evidence before publishing", () => {
  assert.match(html, /data-owner-catalog-evidence/);
  assert.match(html, /evidence\.length<8/);
  assert.match(html, /mapping_evidence|evidence_reference/);
  assert.match(html, /catalog_version:version/);
});

test("catalog publication remains Platform Owner-only and server-authorized", () => {
  const action = edge.slice(
    edge.indexOf('if (action === "erp-publish-tenant-product-catalog")'),
    edge.indexOf('if (action === "erp-map-tenant-recipe-scope")')
  );
  assert.match(action, /if \(!isOwner\)/);
  assert.match(action, /owner_approved_explicit/);
  assert.match(action, /publish_product_catalog/);
  assert.match(action, /p_branch_ids:branchIds/);
});

test("price policy dropdown does not present legacy base product prices as resolved customer prices", () => {
  assert.match(html, /fillSelect\('customerPriceProduct',products,'id',p=>p\.name,'Pilih produk'\)/);
  assert.doesNotMatch(html, /fillSelect\('customerPriceProduct',products,'id',p=>p\.name\+' · '\+money\(p\.unit_price_idr\)/);
});
