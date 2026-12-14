import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const script = readFileSync(
  new URL("../../scripts/qa/reseller-sales-order-staging.mjs", import.meta.url),
  "utf8",
);
const workflow = readFileSync(
  new URL("../../.github/workflows/staging-reseller-sales-order-e2e.yml", import.meta.url),
  "utf8",
);
const fixtureDiscovery = readFileSync(
  new URL("../../scripts/qa/reseller-e6-fixture-discovery.mjs", import.meta.url),
  "utf8",
);

test("reseller staging order E2E is explicitly gated and staging-environment only", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /push:\s*\n\s*branches: \[staging\]/);
  assert.match(workflow, /confirm_staging_mutations/);
  assert.match(workflow, /inputs\.confirm_staging_mutations == true/);
  assert.match(workflow, /vars\.RESELLER_ORDER_E2E_FIXTURE_READY == 'true'/);
  assert.match(workflow, /\[run-reseller-order-e2e\]/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.doesNotMatch(workflow, /production/i);
});

test("reseller order E2E uses authenticated Edge actions, not direct business-table writes", () => {
  assert.match(script, /tokenForExistingUser/);
  assert.match(script, /erp-list-reseller-order-catalog/);
  assert.match(script, /erp-create-reseller-sales-order/);
  assert.match(script, /erp-list-reseller-sales-orders/);
  assert.doesNotMatch(script, /\.from\(["']reseller_sales_orders["']\)\.insert/);
  assert.doesNotMatch(script, /INSERT INTO public\.reseller_sales_orders/i);
});

test("reseller order E2E reconciles all six durable evidence dimensions", () => {
  for (const table of [
    "reseller_sales_orders",
    "reseller_sales_order_items",
    "reseller_order_price_snapshots",
    "reseller_order_events",
    "reseller_order_idempotency",
  ]) assert.match(script, new RegExp(table));
  assert.match(script, /payment_status,fulfillment_status/);
  assert.match(script, /policy_version/);
  assert.match(script, /replayed, true/);
  assert.match(script, /authenticatedHistoryRead: true/);
});

test("reseller order E2E remains order-only and revokes its temporary session", () => {
  assert.match(script, /revokeLocalSession/);
  assert.match(script, /order-only; payment, stock, production, fulfillment and Finance E6 remain separate/);
});

test("reseller sales-order E2E resolves tenant and branch IDs from canonical Staging fixture keys", () => {
  assert.match(script, /discoverResellerE6Fixture/);
  assert.match(script, /const resellerTenantId = fixture\.tenantId/);
  assert.match(script, /const resellerBranchId = fixture\.branchId/);
  assert.doesNotMatch(script, /aa712d6a-ffc5-44c5-a15b-11054b83b26c|a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a/);
  assert.match(fixtureDiscovery, /higoadrzxnhzbbwhdbmh\.supabase\.co/);
});
