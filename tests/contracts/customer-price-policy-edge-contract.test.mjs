import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("Owner price-policy actions are registered behind the catalog action gate", () => {
  assert.match(edge, /"admin-list-customer-price-policies": "catalog"/);
  assert.match(edge, /"admin-list-price-scopes": "catalog"/);
  assert.match(edge, /"admin-set-customer-price-tier": "catalog"/);
  assert.match(edge, /"erp-map-reseller-order-catalog": "catalog"/);
});

test("only Platform Owner may list or mutate customer price policies", () => {
  const list = edge.slice(edge.indexOf('if (action === "admin-list-customer-price-policies")'), edge.indexOf('if (action === "admin-set-customer-price-tier")'));
  const set = edge.slice(edge.indexOf('if (action === "admin-set-customer-price-tier")'), edge.indexOf('if (action === "admin-upload-product-photo")'));
  assert.match(list, /if \(!isPlatformOwner\)/);
  assert.match(set, /if \(!isPlatformOwner\)/);
  assert.match(list, /dlice_list_customer_price_policies/);
  assert.match(set, /dlice_set_customer_price_tier/);
});

test("Edge Function derives the D'Lice seller tenant server-side when omitted", () => {
  const set = edge.slice(edge.indexOf('if (action === "admin-set-customer-price-tier")'), edge.indexOf('if (action === "admin-upload-product-photo")'));
  assert.match(set, /from\("tenants"\)/);
  assert.match(set, /eq\("slug", "dlice-default"\)/);
  assert.match(set, /resolvedSellerTenantId/);
});

test("Edge Function validates quantity, IDR price, effective dates and idempotency before RPC", () => {
  const set = edge.slice(edge.indexOf('if (action === "admin-set-customer-price-tier")'), edge.indexOf('if (action === "admin-upload-product-photo")'));
  for (const token of ["Number.isSafeInteger(minQuantity)", "Number.isSafeInteger(unitPriceIdr)", "unitPriceIdr <= 0", "effectiveFrom.getTime()", "reason.length < 8", "idempotencyKey.length < 8"]) {
    assert(set.includes(token), "missing validation: " + token);
  }
  assert.match(set, /p_min_quantity: minQuantity/);
  assert.match(set, /p_max_quantity: maxQuantity/);
  assert.match(set, /p_effective_from: effectiveFrom\.toISOString\(\)/);
});

test("Owner price scope discovery is tenant-filtered and exposes only active regions and branches", () => {
  const scopes = edge.slice(edge.indexOf('if (action === "admin-list-price-scopes")'), edge.indexOf('if (action === "admin-list-customer-price-policies")'));
  assert.match(scopes, /if \(!isPlatformOwner\)/);
  assert.match(scopes, /from\("tenant_regions"\)/);
  assert.match(scopes, /from\("branches"\)/);
  assert.match(scopes, /eq\("tenant_id", seller\.id\)/);
  assert.match(scopes, /eq\("is_active", true\)/);
  assert.match(scopes, /eq\("status", "active"\)/);
});

test("reseller catalog mapping is Platform Owner-only and does not publish public branch capacity", () => {
  const mapping = edge.slice(edge.indexOf('if (action === "erp-map-reseller-order-catalog")'), edge.indexOf('if (action === "admin-upload-product-photo")'));
  assert.match(mapping, /if \(!isPlatformOwner\)/);
  assert.match(mapping, /dlice_map_reseller_order_catalog_atomic/);
  assert.match(mapping, /public_branch_capacity_created: false/);
  assert.doesNotMatch(mapping, /branch_product_capacity|publish_product_catalog/);
});

test("reseller price policies fail closed outside the central quantity-tier scope", () => {
  const set = edge.slice(edge.indexOf('if (action === "admin-set-customer-price-tier")'), edge.indexOf('if (action === "erp-map-reseller-order-catalog")'));
  assert.match(set, /customerType === "reseller" && scope !== "central"/);
  assert.match(set, /scope regional\/cabang belum menjadi dasar harga order reseller/);
});

test("public list-products resolves only the standard buyer price through the server policy RPC", () => {
  const listStart = edge.indexOf('if (action === "list-products")');
  const listEnd = edge.indexOf("\n  if (action === ", listStart + 5);
  const list = edge.slice(listStart, listEnd);
  assert.match(list, /dlice_resolve_customer_product_price/);
  assert.match(list, /p_customer_type: "standard"/);
  assert.match(list, /p_quantity: 1/);
  assert.match(list, /unit_price_idr: Number\(resolvedPrice\.unitPriceIdr\)/);
  assert.match(list, /Number\(resolvedPrice\.unitPriceIdr\) <= 0/);
  assert.match(list, /Number\(resolvedPrice\.policyVersion\) < 1/);
  assert.doesNotMatch(list, /p_customer_type: "reseller"|from\("customer_price_policies"\)|from\("reseller_sales_orders"\)/);
  assert.match(list, /pricedProducts\.some\(\(product\) => product === null\)/);
  assert.doesNotMatch(list, /unit_price_idr: null/);
});
