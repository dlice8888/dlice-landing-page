import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edgeFunction = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

const script = readFileSync(
  new URL("../../scripts/qa/reseller-sales-order-staging.mjs", import.meta.url),
  "utf8",
);
const workflow = readFileSync(
  new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url),
  "utf8",
);

test("reseller staging order E2E is explicitly gated and staging-environment only", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /push:\s*\n\s*branches: \[staging, feat\/owner-reseller-price-list-import-20261221, chore\/staging-role-account-identifiers\]/);
  assert.match(workflow, /confirm_reseller_order_mutations/);
  assert.match(workflow, /inputs\.confirm_reseller_order_mutations == true/);
  assert.match(workflow, /vars\.RESELLER_ORDER_E2E_FIXTURE_READY == 'true'/);
  assert.match(workflow, /\[run-reseller-order-e2e\]/);
  assert.match(workflow, /\[confirm_staging_mutations=true\]/);
  assert.match(workflow, /refs\/heads\/chore\/staging-role-account-identifiers/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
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


test("reseller Edge date guard accepts valid ISO calendar-date shape", () => {
  const pattern = edgeFunction.match(/if \(!\/(.+?)\/\.test\(fulfillmentDate\)/)?.[1];
  assert.ok(pattern, "reseller fulfillment-date guard must exist");
  assert.equal(new RegExp(pattern).test("2026-12-15"), true, "valid YYYY-MM-DD must pass the Edge shape guard");
  assert.equal(new RegExp(pattern).test("2026-2-5"), false, "non-padded dates must fail the Edge shape guard");
});
