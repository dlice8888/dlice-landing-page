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
  assert.match(sql, /SELECT plan\(57\);/);
  assert.match(sql, /provisional order has no immutable price snapshots before cutoff/i);
  assert.match(sql, /same edit idempotency key replays the original result/i);
  assert.match(sql, /database scheduler wrapper finalizes due orders without a service-role JWT/i);
  assert.match(sql, /finalizer applies the highest reached quantity tier/i);
  assert.match(sql, /payment status cannot change while the order price is provisional/i);
  assert.match(sql, /active tenant membership without branch assignment cannot create a reseller order/i);
  assert.match(sql, /active tenant membership without branch assignment cannot edit a reseller order/i);
  assert.match(sql, /tenant membership without branch assignment cannot list reseller order history/i);
  assert.match(sql, /tenant owner fixture has no branch assignment and relies on tenant-wide membership scope/i);
  assert.match(sql, /tenant Owner can list reseller orders with tenant-wide membership scope/i);
  assert.match(sql, /payment remains blocked after cutoff until HQ approves the finalized order/i);
  assert.match(sql, /Platform Owner can approve the finalized reseller order/i);
  assert.match(sql, /same approval decision and reason replay idempotently/i);
  assert.match(sql, /decided HQ approval record cannot be changed or deleted/i);
  assert.match(sql, /SELECT \* FROM finish\(\);/);
  assert.match(sql, /ROLLBACK;\s*$/);
});
