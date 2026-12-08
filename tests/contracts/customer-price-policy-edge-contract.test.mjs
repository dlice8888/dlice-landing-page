import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("Owner price-policy actions are registered behind the catalog action gate", () => {
  assert.match(edge, /"admin-list-customer-price-policies": "catalog"/);
  assert.match(edge, /"admin-set-customer-price-tier": "catalog"/);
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
  for (const token of ["Number.isSafeInteger(minQuantity)", "Number.isSafeInteger(unitPriceIdr)", "effectiveFrom.getTime()", "reason.length < 8", "idempotencyKey.length < 8"]) {
    assert(set.includes(token), "missing validation: " + token);
  }
  assert.match(set, /p_min_quantity: minQuantity/);
  assert.match(set, /p_max_quantity: maxQuantity/);
  assert.match(set, /p_effective_from: effectiveFrom\.toISOString\(\)/);
});
