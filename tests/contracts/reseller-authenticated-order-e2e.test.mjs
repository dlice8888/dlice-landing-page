import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const edgeFunction=readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const script=readFileSync(new URL("../../scripts/qa/reseller-sales-order-staging.mjs",import.meta.url),"utf8");
const workflow=readFileSync(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml",import.meta.url),"utf8");
const s=workflow.indexOf("  authenticated-reseller-order:");
const e=workflow.indexOf("  provision-reseller-permission-fixture:",s+1);
assert.ok(s>=0&&e>s);
const job=workflow.slice(s,e);
test("reseller order E2E is explicit, manual-only and Staging-only",()=>{
 assert.match(job,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(job,/github\.event_name == 'workflow_dispatch'/);
 assert.match(job,/inputs\.confirm_reseller_order_mutations == true/);
 assert.match(job,/vars\.RESELLER_ORDER_E2E_FIXTURE_READY == 'true'/);
 assert.match(job,/environment:\s*staging/);
 assert.match(job,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
 assert.doesNotMatch(job,/production/i);
});
test("reseller order E2E uses authenticated Edge actions, not direct business-table writes",()=>{
 assert.match(script,/tokenForExistingUser/);
 assert.match(script,/erp-list-reseller-order-catalog/);
 assert.match(script,/erp-create-reseller-sales-order/);
 assert.match(script,/erp-list-reseller-sales-orders/);
 assert.doesNotMatch(script,/\.from\(["']reseller_sales_orders["']\)\.insert/);
 assert.doesNotMatch(script,/INSERT INTO public\.reseller_sales_orders/i);
});
test("reseller order E2E reconciles durable evidence and revokes its temporary session",()=>{
 for(const table of ["reseller_sales_orders","reseller_sales_order_items","reseller_order_price_snapshots","reseller_order_events","reseller_order_idempotency"])assert.match(script,new RegExp(table));
 assert.match(script,/payment_status,fulfillment_status/);
 assert.match(script,/policy_version/);
 assert.match(script,/revokeLocalSession/);
 assert.match(edgeFunction,/erp-create-reseller-sales-order/);
});
