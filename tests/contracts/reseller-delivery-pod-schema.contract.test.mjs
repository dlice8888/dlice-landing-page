import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(new URL("../../supabase/migrations/20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql", import.meta.url), "utf8");
const pgtap = await readFile(new URL("../../supabase/tests/reseller_delivery_pod_branch_revenue_recognition.test.sql", import.meta.url), "utf8");

test("reseller POD schema is tenant-scoped and private by default", () => {
  for (const value of [
    "reseller_order_delivery_dispatches",
    "reseller_order_delivery_dispatch_items",
    "reseller_order_delivery_proofs",
    "ENABLE ROW LEVEL SECURITY",
    "FORCE ROW LEVEL SECURITY",
    "USING (false) WITH CHECK (false)",
    "REVOKE ALL",
    "GRANT SELECT,INSERT,UPDATE",
  ]) assert.ok(migration.includes(value), "missing POD schema control: " + value);
});

test("POD revenue recognition requires paid approved order, verified evidence and seller branch scope", () => {
  for (const value of [
    "reseller_recognize_order_fulfillment_from_pod_atomic",
    "RESELLER_FULFILLMENT_SERVICE_ROLE_REQUIRED",
    "RESELLER_DELIVERY_NOT_CONFIRMED",
    "RESELLER_VERIFIED_POD_REQUIRED",
    "RESELLER_ORDER_NOT_READY_FOR_RECOGNITION",
    "RESELLER_FULFILLMENT_BRANCH_ASSIGNMENT_REQUIRED",
    "RESELLER_DELIVERED_QUANTITY_EXCEEDS_ORDER",
    "RESELLER_FULFILLMENT_EXCEEDS_ORDER_TOTAL",
    "reseller_customer_advance",
    "reseller_sales_revenue",
    "RESELLER_FULFILLMENT_IDEMPOTENCY_CONFLICT",
  ]) assert.ok(migration.includes(value), "missing POD recognition guard: " + value);
  assert.doesNotMatch(migration, /INSERT INTO public\.orders|INSERT INTO public\.payment_records/);
});

test("POD pgTAP asserts ACL, RLS, immutable evidence and accounting guards", () => {
  assert.match(pgtap, /SELECT plan\(45\)/);
  for (const value of [
    "service_role can execute POD recognition RPC",
    "authenticated cannot execute POD recognition RPC",
    "recognition requires verified POD",
    "recognition requires seller branch assignment",
    "POD evidence mutation is rejected",
  ]) assert.ok(pgtap.includes(value));
});
