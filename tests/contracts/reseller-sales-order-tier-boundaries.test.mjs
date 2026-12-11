import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const sql = readFileSync(
  new URL("../../supabase/tests/reseller_sales_order.test.sql", import.meta.url),
  "utf8",
);

test("reseller SQL acceptance covers inclusive lower and upper quantity boundaries", () => {
  assert.match(sql, /quantity at the 10-unit tier minimum resolves the tier inclusively/i);
  assert.match(sql, /quantity at the 20-unit tier maximum resolves the tier inclusively/i);
  assert.match(sql, /lower quantity tier minimum is inclusive/i);
  assert.match(sql, /lower quantity tier maximum is inclusive/i);
  assert.match(sql, /upper quantity tier minimum is inclusive/i);
  assert.match(sql, /open-ended upper tier accepts quantities above its minimum/i);
});

test("reseller SQL acceptance rejects future, expired, and missing price tiers", () => {
  assert.match(sql, /future-dated quantity tier is not active before its effective_from/i);
  assert.match(sql, /expired quantity tier is not active after its effective_to/i);
  assert.match(sql, /quantity without any configured tier is rejected/i);
  assert.match(sql, /RESELLER_PRICE_TIER_NOT_FOUND/i);
});

test("reseller SQL acceptance keeps fixtures transactional and rolls them back", () => {
  assert.match(sql, /^BEGIN;/);
  assert.match(sql, /SELECT plan\(24\);/);
  assert.match(sql, /SELECT \* FROM finish\(\);/);
  assert.match(sql, /ROLLBACK;\s*$/);
});
