import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const checkout = await readFile(new URL("../../supabase/migrations/20261208144423_public_checkout_owner_price_snapshot.sql", import.meta.url), "utf8");

test("public landing catalog exposes only active Owner-approved D'Lice tenant mappings", () => {
  const handler = edge.slice(edge.indexOf('if (action === "list-products")'), edge.indexOf('if (action === "get-payment-instructions")'));
  assert.match(handler, /from\("tenants"\)/);
  assert.match(handler, /eq\("slug", "dlice-default"\)/);
  assert.match(handler, /from\("tenant_product_catalog"\)/);
  assert.match(handler, /eq\("tenant_id", seller\.id\)/);
  assert.match(handler, /eq\("is_active", true\)/);
  assert.match(handler, /eq\("mapping_status", "approved"\)/);
  assert.match(handler, /\.in\("id", productIds\)/);
});

test("public catalog never publishes the legacy global product price", () => {
  const handler = edge.slice(edge.indexOf('if (action === "list-products")'), edge.indexOf('if (action === "get-payment-instructions")'));
  assert.doesNotMatch(handler, /select\([^\n]*unit_price_idr/);
  assert.match(handler, /dlice_resolve_customer_product_price/);
  assert.match(handler, /p_customer_type: "standard"/);
  assert.match(handler, /unit_price_idr: Number\(resolvedPrice\.unitPriceIdr\)/);
  assert.doesNotMatch(handler, /p_customer_type: "reseller"/);
});

test("public checkout resolves Standard price from the database policy and snapshots it atomically", () => {
  assert.match(checkout, /'standard'/);
  assert.match(checkout, /price_policy_id/);
  assert.match(checkout, /price_policy_version/);
  assert.match(checkout, /price_snapshot/);
  assert.match(checkout, /order_items_price_snapshot_immutable/);
});

test("public order creation does not require or trust legacy products.unit_price_idr", () => {
  const start = edge.indexOf('if (action === "create-order") {', edge.indexOf('if (action === "confirm-receipt")'));
  const end = edge.indexOf('if (action === "declare-payment" || action === "upload-proof")', start);
  const handler = edge.slice(start, end);
  assert.match(handler, /select\("id,slug,is_active"\)/);
  assert.match(handler, /create_order_with_reservations/);
  assert.doesNotMatch(handler, /select\("id,slug,unit_price_idr/);
  assert.doesNotMatch(handler, /p_unit_price_idr/);
});

test("public branch discovery and checkout are restricted to the D'Lice seller tenant", () => {
  const branchStart = edge.indexOf('if (action === "list-online-branches")');
  const branchEnd = edge.indexOf('if (action === "create-order")', branchStart);
  const branchHandler = edge.slice(branchStart, branchEnd);
  assert.match(branchHandler, /eq\("slug","dlice-default"\)/);
  assert.match(branchHandler, /eq\("tenant_id",seller\.id\)/);

  const checkoutStart = edge.indexOf('if (action === "create-order") {', edge.indexOf('if (action === "confirm-receipt")'));
  const checkoutEnd = edge.indexOf('if (action === "declare-payment" || action === "upload-proof")', checkoutStart);
  const checkoutHandler = edge.slice(checkoutStart, checkoutEnd);
  assert.match(checkoutHandler, /eq\("slug","dlice-default"\)/);
  assert.match(checkoutHandler, /eq\("tenant_id",seller\.id\)/);
});
