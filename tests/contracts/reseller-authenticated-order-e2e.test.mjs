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

const resellerOrderStart = workflow.indexOf("  authenticated-reseller-order:");
const resellerOrderEnd = workflow.indexOf("  provision-reseller-permission-fixture:", resellerOrderStart);
const resellerOrderJob = workflow.slice(resellerOrderStart, resellerOrderEnd);

test("reseller staging order E2E is explicitly gated and staging-environment only", () => {
  assert.ok(resellerOrderStart >= 0 && resellerOrderEnd > resellerOrderStart);
  assert.match(workflow, /workflow_dispatch:/);
  assert.ok(resellerOrderJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(resellerOrderJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(resellerOrderJob.includes("inputs.confirm_reseller_order_mutations == true"));
  assert.ok(resellerOrderJob.includes("vars.RESELLER_ORDER_E2E_FIXTURE_READY == 'true'"));
  assert.doesNotMatch(resellerOrderJob, /run-reseller-order-e2e/);
  assert.ok(!resellerOrderJob.includes("refs/heads/chore/staging-role-account-identifiers"));
  assert.ok(resellerOrderJob.includes("https://higoadrzxnhzbbwhdbmh.supabase.co"));
  assert.match(resellerOrderJob, /environment: staging/);
  assert.match(resellerOrderJob, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.doesNotMatch(resellerOrderJob, /production/i);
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
