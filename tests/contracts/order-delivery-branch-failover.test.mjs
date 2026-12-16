import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);
const page = await readFile(new URL("../../index.html", import.meta.url), "utf8");
const migration = await readFile(
  new URL("../../supabase/migrations/20261214123000_order_branch_failover_primary_preference.sql", import.meta.url),
  "utf8",
);

test("delivery checkout requires a five-digit postal code before invoking routing", () => {
  assert.match(edge, /const deliveryPostalCode=safeText\(body\.postal_code,5\)/);
  assert.match(edge, /\^\[0-9\]\{5\}\$/);
  assert.match(edge, /create_order_with_reservations_with_failover/);
  assert.match(edge, /postal_code:deliveryPostalCode/);
  assert.match(edge, /if\(!chosen&&requestedBranchId&&receivingMethodKey==="delivery"\)/);
  assert.match(edge, /eq\("id",selectedBranchId\)\.eq\("tenant_id",seller\.id\)/);
});

test("pickup remains on the canonical checkout RPC without delivery failover", () => {
  assert.match(edge, /receivingMethodKey==="delivery"\?"create_order_with_reservations_with_failover":"create_order_with_reservations"/);
});

test("browser collects postal code only as delivery input and sends it to the server", () => {
  assert.match(page, /id="deliveryPostalCode"/);
  assert.match(page, /autocomplete="postal-code"/);
  assert.match(page, /deliveryPostalCode'\)\.required=method==='Delivery \/ diantar'/);
  assert.match(page, /postal_code:d\.get\('receiveMethod'\)==='Delivery \/ diantar'\?d\.get\('deliveryPostalCode'\):''/);
});

test("server-side failover retries only branch-specific capacity and cutoff failures", () => {
  assert.match(migration, /FOR v_candidate IN[\s\S]*?branch_service_areas/);
  assert.match(migration, /public\.create_order_with_reservations\([\s\S]*?EXCEPTION[\s\S]*?branch_capacity_exceeded[\s\S]*?CONTINUE/);
  assert.match(migration, /primary_branch_unavailable_failover/);
  assert.match(migration, /orders_branch_selection_source_check[\s\S]*?service_area_failover/);
  assert.match(migration, /postal_code_not_serviceable/);
  assert.match(migration, /WHERE b\.id=v_primary_branch_id[\s\S]*?a\.tenant_id=v_tenant_id/);
  assert.doesNotMatch(migration, /a\.branch_id=v_primary_branch_id/);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.create_order_with_reservations_with_failover[\s\S]*?GRANT EXECUTE ON FUNCTION public\.create_order_with_reservations_with_failover[\s\S]*?service_role/);
});
