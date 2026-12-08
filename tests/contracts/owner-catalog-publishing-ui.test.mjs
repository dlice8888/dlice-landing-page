import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);

test("Owner catalog publisher is explicit, tenant-scoped, and excludes QA products", async () => {
  const html = await readFile(new URL("erp.html", root), "utf8");
  const edge = await readFile(new URL("supabase/functions/dlice-orders/index.ts", root), "utf8");
  assert.match(html, /id="catalogView"/);
  assert.match(html, /ownerCatalogPublishForm/);
  assert.match(html, /data-owner-catalog-evidence/);
  assert.match(html, /data-owner-catalog-branch/);
  assert.match(html, /erp-publish-tenant-product-catalog/);
  assert.match(edge, /action === "erp-list-tenant-product-catalog"/);
  assert.match(edge, /action === "erp-publish-tenant-product-catalog"[\s\S]{0,140}isPlatformOwner/);
  assert.match(edge, /action === "erp-list-tenant-product-catalog"[\s\S]{0,140}isPlatformOwner/);
  assert.match(edge, /action === "admin-list-products"[\s\S]{0,160}isPlatformOwner/);
  assert.match(edge, /publishableProducts\.some/);
  assert.match(edge, /publishableBranches\.some/);
  assert.match(edge, /accepts_online_orders!==true/);
  assert.match(edge, /CATALOG_MAPPING_EVIDENCE_REQUIRED|owner_approved_explicit/);
  // The handler enforces the stronger server-derived Platform Owner identity,
  // not the legacy/global isOwner UI helper.
  assert.match(edge, /if \(!isPlatformOwner\)/);
});
