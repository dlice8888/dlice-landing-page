import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("catalog staff cannot create a product with an owner-controlled price", () => {
  const handler = edge.slice(edge.indexOf('if (action === "admin-save-product")'), edge.indexOf('if (action === "admin-configure-product")'));
  assert.match(handler, /if \(!isPlatformOwner\)/);
  assert.match(handler, /if \(!id && price !== null\)/);
  assert.match(handler, /if \(price !== currentProduct\.unit_price_idr\)/);
  assert.match(handler, /Harga produk hanya dapat diubah oleh Owner/);
});

test("catalog staff may maintain metadata without changing the current price", () => {
  const handler = edge.slice(edge.indexOf('if (action === "admin-save-product")'), edge.indexOf('if (action === "admin-configure-product")'));
  assert.match(handler, /from\("products"\)\.select\("unit_price_idr"\)/);
  assert.match(handler, /unit_price_idr: price/);
  assert.match(handler, /currentProduct\.unit_price_idr/);
});

test("head-office product capacity configuration cannot mutate prices without Owner identity", () => {
  const handler = edge.slice(edge.indexOf('if (action === "admin-configure-product")'), edge.indexOf('if (action === "admin-proof-url")'));
  assert.match(handler, /if \(!isPlatformOwner && price !== product\.unit_price_idr\)/);
  assert.match(handler, /if \(isPlatformOwner\)/);
  assert.match(handler, /product_capacity/);
  assert.match(handler, /Harga produk hanya dapat diubah oleh Owner/);
});

test("catalog editor preserves current price when price field is omitted", () => {
  const handler = edge.slice(edge.indexOf('if (action === "admin-save-product")'), edge.indexOf('if (action === "admin-configure-product")'));
  assert.match(handler, /hasPriceInput = Object\.prototype\.hasOwnProperty\.call\(body, "unit_price_idr"\)/);
  assert.match(handler, /if \(!hasPriceInput\)/);
  assert.match(handler, /values\.unit_price_idr = currentProduct\.unit_price_idr/);
});
