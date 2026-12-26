import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");

test("one canonical reseller workflow preserves separate Owner, pricing, Cookies, order and E6 jobs", () => {
  for (const job of ["owner-import:", "resolver-boundaries:", "authenticated-reseller-e6:", "cookies-reseller-order:", "authenticated-reseller-order:", "provision-reseller-permission-fixture:"]) {
    assert.ok(workflow.includes(job), "missing reseller workflow job: " + job);
  }
  for (const input of ["confirm_owner_price_import:", "confirm_reseller_price_boundaries:", "confirm_reseller_e6_mutations:", "confirm_cookies_order_mutations:", "confirm_reseller_order_mutations:", "confirm_reseller_permission_fixture:"]) {
    assert.ok(workflow.includes(input), "missing independent mutation confirmation: " + input);
  }
  assert.match(workflow, /vars\.RESELLER_E6_FIXTURE_PROVISIONING_READY == 'true'/);
  assert.match(workflow, /vars\.RESELLER_ORDER_E2E_FIXTURE_READY == 'true'/);
  assert.doesNotMatch(workflow, /run-reseller-order-e2e/);
  const resellerJobs = ["owner-import:", "resolver-boundaries:", "authenticated-reseller-e6:", "cookies-reseller-order:", "authenticated-reseller-order:", "provision-reseller-permission-fixture:"];
  const workflowLines = workflow.split("\n");
  for (const job of resellerJobs) {
    const start = workflowLines.findIndex((line) => line === "  " + job);
    assert.ok(start >= 0, "missing job block: " + job);
    let end = start + 1;
    while (end < workflowLines.length && !/^  [A-Za-z0-9_-]+:\\s*$/.test(workflowLines[end])) end += 1;
    const block = workflowLines.slice(start, end).join("\n");
    assert.ok(block.includes("github.ref == 'refs/heads/staging'"), job + " must be Staging-only");
    assert.ok(block.includes("github.event_name == 'workflow_dispatch'"), job + " must be manual-only");
  }
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /cancel-in-progress: false/);
});

test("Owner price approval metadata is required only when Owner import is explicitly confirmed", () => {
  assert.match(workflow, /confirm_owner_price_import == true/);
  assert.match(workflow, /inputs\.confirm_reseller_permission_fixture == true/);
  assert.ok(workflow.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(workflow.includes("needs.migration-reconciliation.outputs.e6_ready == 'true'"));
  assert.match(workflow, /RESELLER_PRICE_EFFECTIVE_FROM/);
  assert.match(workflow, /RESELLER_PRICE_APPROVAL_REFERENCE/);
  assert.match(workflow, /Owner price import requires effective_from/);
  assert.match(workflow, /Owner price import requires approval_reference/);
});

test("all reseller mutation jobs remain staging-only and independently confirmed", () => {
  assert.match(workflow, /inputs\.confirm_reseller_e6_mutations == true/);
  assert.match(workflow, /inputs\.confirm_cookies_order_mutations == true/);
  assert.match(workflow, /inputs\.confirm_reseller_order_mutations == true/);
  assert.match(workflow, /inputs\.confirm_reseller_price_boundaries == true/);
  assert.match(workflow, /inputs\.confirm_owner_price_import == true/);
  assert.match(workflow, /inputs\.confirm_reseller_permission_fixture == true/);
  assert.ok(workflow.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(workflow.includes("needs.migration-reconciliation.outputs.e6_ready == 'true'"));
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
});
