import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const runtime = readFileSync("tests/runtime/dlice-cross-module-negative-acceptance.mjs", "utf8");
const workflow = readFileSync(".github/workflows/staging-tenant-isolation-acceptance.yml", "utf8");

test("cross-module negative acceptance covers P2P, O2C, Finance, and impossible-ID boundaries", () => {
  for (const action of [
    "erp-list-purchase-orders",
    "erp-list-fulfillment-orders",
    "erp-list-settlements",
    "erp-create-settlement",
    "erp-create-cash-reconciliation",
    "erp-receive-purchase-order",
    "erp-update-fulfillment",
    "erp-transition-stock-transfer",
    "erp-post-stock-count",
  ]) assert.ok(runtime.includes(action), `missing action coverage: ${action}`);
  assert.match(runtime, /own\.status === 200/);
  assert.match(runtime, /foreign\.status === 403/);
  assert.match(runtime, /result\.status === 403/);
  assert.match(runtime, /result\.status === 404/);
  assert.match(runtime, /noValidWritePayloadSent: true/);
  assert.match(runtime, /impossibleIdUsed: true/);
  assert.match(runtime, /revokeLocalSession/);
  assert.match(runtime, /secretValuesPrinted: false/);
});

test("protected staging acceptance runs and retains cross-module negative evidence", () => {
  assert.match(workflow, /node tests\/runtime\/dlice-cross-module-negative-acceptance\.mjs/);
  assert.match(workflow, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(workflow, /environment:\s*staging/);
  assert.match(workflow, /cross-module-negative-evidence\.jsonl/);
  assert.match(workflow, /CROSS_MODULE_EXIT_CODE/);
});
