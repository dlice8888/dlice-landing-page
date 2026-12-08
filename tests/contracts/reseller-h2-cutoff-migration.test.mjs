import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(
  new URL("../../supabase/migrations/20261208141158_reseller_h2_cutoff_guard.sql", import.meta.url),
  "utf8",
);

test("database H-2 guard uses business-local calendar date and strict midnight cutoff", () => {
  assert.match(migration, /p_fulfillment_date\s*-\s*2/);
  assert.match(migration, /v_placed_at\s+timestamptz\s*:=\s*statement_timestamp\(\)/i);
  assert.match(migration, /v_placed_at\s+at time zone\s+v_timezone/i);
  assert.match(migration, /v_placed_local::date\s*>=\s*v_cutoff_date/);
  assert.match(migration, /RESELLER_ORDER_H2_CUTOFF_PASSED/);
});

test("database H-2 guard fails closed for missing date, timestamp, and timezone", () => {
  assert.match(migration, /RESELLER_ORDER_FULFILLMENT_DATE_REQUIRED/);
  assert.match(migration, /RESELLER_ORDER_TIMEZONE_REQUIRED/);
  assert.match(migration, /RESELLER_ORDER_TIMEZONE_INVALID/);
});

test("database H-2 guard is not callable by browser roles", () => {
  assert.match(migration, /revoke all on function public\.dlice_assert_reseller_order_cutoff[\s\S]*from public, anon, authenticated/i);
  assert.match(migration, /grant execute on function public\.dlice_assert_reseller_order_cutoff\(date,\s*text\)\s+to service_role/i);
  assert.doesNotMatch(migration, /dlice_assert_reseller_order_cutoff\(date,\s*text,\s*timestamptz\)/i);
});
