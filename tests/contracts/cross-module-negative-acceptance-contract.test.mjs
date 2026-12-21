import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const runtime = readFileSync("tests/runtime/dlice-cross-module-negative-acceptance.mjs", "utf8");
const workflow = readFileSync(".github/workflows/staging-tenant-isolation-acceptance.yml", "utf8");
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");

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
  assert.match(runtime, /const EXPECTED_CLOSED_GATE_HTTP_STATUS = 423;/);
  assert.match(runtime, /own\.status === 200 && ownScoped && foreign\.status === 403/);
  assert.match(runtime, /P2P-BRANCH-SCOPE[\s\S]*?"branch-scoped"/);
  assert.match(runtime, /O2C-BRANCH-GATE-CLOSED[\s\S]*?"gate-closed"/);
  assert.match(runtime, /own\.status === EXPECTED_CLOSED_GATE_HTTP_STATUS/);
  assert.match(runtime, /foreign\.status === EXPECTED_CLOSED_GATE_HTTP_STATUS/);
  assert.match(runtime, /branchScopeAuthorization:[\s\S]*"NOT_EVALUATED_WHILE_GATE_CLOSED"/);
  assert.match(runtime, /roleSpecificFinanceAuthorization: "NOT_EVALUATED_WHILE_GATE_CLOSED"/);
  assert.match(runtime, /targetRecordLookup: "NOT_REACHED_WHILE_GATE_CLOSED"/);
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge, /shouldBlockTenantSensitiveAction\(action,\s*isPlatformOwner\)/);
  assert.match(runtime, /noValidWritePayloadSent: true/);
  assert.match(runtime, /expectedMode === "gate-closed" \? "BLOCKED" : "PASS"/);
  assert.match(runtime, /authorizationEvaluated: evidence\.authorizationEvaluated === true/);
  assert.match(runtime, /expectedDeny \? "PASS" : "FAIL"/);
  assert.match(runtime, /expectedGateDenial: expectedDeny/);
  assert.match(runtime, /expectedGateDenialPass/);
  assert.match(runtime, /roleSpecificFinanceAuthorization: "NOT_EVALUATED_WHILE_GATE_CLOSED"/);
  assert.match(runtime, /status === "BLOCKED" \? 2 : 1/);
  assert.match(runtime, /expectedMode === "gate-closed" \? "BLOCKED" : "PASS"/);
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
  assert.match(workflow, /fix\/cross-module-423-blocked-and-pr-inventory-20261221/);
});
