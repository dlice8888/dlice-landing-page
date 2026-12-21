import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const runtime = readFileSync("tests/runtime/dlice-cross-module-negative-acceptance.mjs", "utf8");
const workflow = readFileSync(".github/workflows/staging-tenant-isolation-acceptance.yml", "utf8");
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const permissions = readFileSync("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");

test("cross-module read acceptance proves P2P, O2C and Finance tenant boundaries", () => {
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
  ]) assert.ok(runtime.includes(action), \`missing action coverage: \${action}\`);
  assert.match(runtime, /P2P-BRANCH-SCOPE[\\s\\S]*?"branch-scoped"/);
  assert.match(runtime, /O2C-BRANCH-SCOPE[\\s\\S]*?"branch-scoped"/);
  assert.match(runtime, /FINANCE-MANAGER-DENY/);
  assert.match(runtime, /FINANCE-OWN-TENANT-READ/);
  assert.match(runtime, /FINANCE-FOREIGN-TENANT-DENY/);
  assert.match(edge, /hasHQPermissionForTenant\\("finance",tenantId\\)/);
  assert.match(edge, /q\\.in\\("tenant_id",financeTenantIds\\)/);
  assert.match(permissions, /"erp-list-fulfillment-orders"/);
  assert.match(permissions, /"erp-list-settlements"/);
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge, /shouldBlockTenantSensitiveAction\\(action,\\s*isPlatformOwner\\)/);
  assert.match(runtime, /EXPECTED_CLOSED_GATE_HTTP_STATUS = 423/);
  assert.match(runtime, /FINANCE-CREATE-SETTLEMENT-DENY/);
  assert.match(runtime, /FINANCE-CREATE-CASH-DENY/);
  assert.match(runtime, /noValidWritePayloadSent: true/);
  assert.match(runtime, /targetRecordLookup: "NOT_REACHED_WHILE_GATE_CLOSED"/);
  assert.match(runtime, /expectedMode === "gate-closed" \\? "BLOCKED" : "PASS"/);
  assert.match(runtime, /authorizationEvaluated: status !== "BLOCKED"/);
  assert.match(runtime, /status === "BLOCKED" \\? 2 : 1/);
  assert.match(runtime, /impossibleIdUsed: true/);
  assert.match(runtime, /revokeLocalSession/);
  assert.match(runtime, /secretValuesPrinted: false/);
});

test("protected Staging workflow supplies both existing test identities", () => {
  assert.match(workflow, /node tests\\/runtime\\/dlice-cross-module-negative-acceptance\\.mjs/);
  assert.match(workflow, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(workflow, /STAGING_FINANCE_USER_ID: \\$\\{\\{ secrets\\.STAGING_FINANCE_USER_ID \\}\\}/);
  assert.match(workflow, /environment:\\s*staging/);
  assert.match(workflow, /cross-module-negative-evidence\\.jsonl/);
  assert.match(workflow, /CROSS_MODULE_EXIT_CODE/);
  assert.match(workflow, /fix\\/cross-module-finance-tenant-read-acceptance-20261221/);
});
