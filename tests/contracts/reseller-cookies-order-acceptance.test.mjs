import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const script = readFileSync(new URL("../../scripts/qa/reseller-cookies-order-staging.mjs", import.meta.url), "utf8");
const workflow = readFileSync(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const legacyOrderScript = readFileSync(new URL("../../scripts/qa/reseller-sales-order-staging.mjs", import.meta.url), "utf8");
const priceBoundaryScript = readFileSync(new URL("../../scripts/qa/reseller-price-boundary-staging.mjs", import.meta.url), "utf8");
const resellerE6Script = readFileSync(new URL("../../scripts/qa/reseller-e6-staging.mjs", import.meta.url), "utf8");
const resellerOrderMigration = readFileSync(new URL("../../supabase/migrations/20261208141428_reseller_sales_order_aggregate.sql", import.meta.url), "utf8");

test("Cookies reseller E2E is manual, Staging-only and explicitly mutation-gated", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_cookies_order_mutations:/);
  assert.match(workflow, /15 successful QA orders will remain in Staging as audit evidence and are not auto-deleted/);
  assert.doesNotMatch(workflow, /disposable Cookies reseller order probes/);
  assert.match(workflow, /cookies-reseller-order:[\s\S]*?inputs\.confirm_cookies_order_mutations == true/);
  assert.match(workflow, /refs\/heads\/staging/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
  const cookiesJob = workflow.slice(workflow.indexOf("cookies-reseller-order:"), workflow.indexOf("authenticated-reseller-order:"));
  assert.doesNotMatch(cookiesJob, /STAGING_RESELLER_USER_ID/);
  assert.match(workflow, /CONFIRM_STAGING_MUTATIONS/);
  assert.doesNotMatch(cookiesJob, /production/i);
});

test("Cookies order acceptance covers all four Owner-approved products and seven price tiers", () => {
  for (const slug of ["bola-salju", "nastar", "lidah-kucing-rainbow", "rambutan-cookies"]) {
    assert.match(script, new RegExp(slug));
  }
  assert.match(script, /product_count: 4/);
  assert.match(script, /price_policy_count: 32/);
  assert.match(script, /quantity_boundary_order_count: orderPayloads.length/);
  assert.match(script, /quantity_boundary_line_count: evidence.length/);
  assert.match(script, /persistent_qa_orders: orderPayloads.length \+ 2/);
  assert.match(script, /reseller_tier_count: 28/);
  assert.match(script, /const tierMins = \[1, 3, 10, 25, 50, 100, 500\]/);
  assert.match(script, /const quantities = \[1, 2, 3, 9, 10, 24, 25, 49, 50, 99, 100, 499, 500\]/);
  assert.match(script, /52 SKU\/quantity combinations with 13 persistent QA orders/);
  assert.match(script, /2026-12-21T17:00:00\+00:00/);
});

test("Cookies order acceptance uses authenticated Edge actions and read-only DB reconciliation", () => {
  assert.match(script, /findActiveOwnerUserId/);
  assert.match(script, /tokenForExistingUser/);
  assert.match(script, /erp-list-reseller-order-catalog/);
  assert.match(script, /erp-create-reseller-sales-order/);
  assert.match(script, /Authorization: "Bearer " \+ accessToken/);
  assert.match(script, /erp-list-reseller-sales-orders/);
  assert.match(script, /reseller_sales_orders/);
  assert.match(script, /reseller_sales_order_items/);
  assert.match(script, /reseller_order_price_snapshots/);
  assert.match(script, /reseller_order_events/);
  assert.match(script, /reseller_order_idempotency/);
  assert.doesNotMatch(script, /INSERT INTO public\.reseller_sales_orders/i);
  assert.doesNotMatch(script, /\.from\(["']reseller_sales_orders["']\)\.insert/);
});

test("Cookies order acceptance verifies H-2 cutoff, immutable snapshots, idempotency and tamper resistance", () => {
  assert.match(script, /jakartaDatePlus\(3\)/);
  assert.match(script, /jakartaDatePlus\(2\)/);
  assert.match(script, /Cutoff pemesanan H-2/);
  assert.match(script, /replayed, true/);
  assert.match(script, /unit_price_idr: 1, line_total_idr: 1, price: 1/);
  assert.match(script, /snapshot\.policy_id/);
  assert.match(script, /snapshot\.policy_version/);
  assert.match(script, /revokeLocalSession/);
  assert.match(script, /CONFIRM_STAGING_MUTATIONS/);
});

test("Cookies order acceptance does not claim HQ order approval or downstream E6", () => {
  assert.match(script, /ORDER APPROVAL IS NOT IMPLEMENTED IN THE CURRENT RPC\/API/);
  assert.match(script, /OUT OF SCOPE FOR ORDER-ONLY ACCEPTANCE/);
});

test("all reseller QA preflights scope active membership to the reseller tenant", () => {
  assert.match(legacyOrderScript, /tenant_id=eq\." \+ encodeURIComponent\(resellerTenantId\)/);
  assert.match(priceBoundaryScript, /tenant_id=eq\." \+ encodeURIComponent\(resellerTenantId\)/);
  assert.match(resellerE6Script, /tenant_id=eq\." \+ encodeURIComponent\(tenantId\)/);
});

test("Cookies order fixture reconciles exactly 15 persisted QA orders and 57 lines", () => {
  assert.match(script, /Exactly 15 successful QA orders should persist/);
  assert.match(script, /Exactly 57 QA order lines should persist/);
  assert.match(script, /persistent_qa_orders: orderPayloads.length \+ 2/);
});

test("reseller idempotent retry is resolved before H-2 cutoff for existing orders", () => {
  const replayIndex = resellerOrderMigration.indexOf("SELECT * INTO v_existing FROM public.reseller_order_idempotency");
  const cutoffIndex = resellerOrderMigration.indexOf("IF (v_now AT TIME ZONE v_timezone)::date >= v_cutoff_date");
  assert.ok(replayIndex >= 0 && cutoffIndex > replayIndex,
    "An existing idempotency record must be replayed before evaluating cutoff for new orders.");
  assert.match(resellerOrderMigration, /RESELLER_ORDER_IDEMPOTENCY_MISMATCH/);
  assert.match(resellerOrderMigration, /Evaluate cutoff only for a new order/);
});
