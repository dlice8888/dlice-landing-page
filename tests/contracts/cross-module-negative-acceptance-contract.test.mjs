import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const runtime = readFileSync("tests/runtime/dlice-cross-module-negative-acceptance.mjs", "utf8");
const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const permissions = readFileSync("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");

test("cross-module read acceptance proves P2P, O2C and Finance tenant boundaries", () => {
  for (const action of [
    "erp-list-purchase-orders", "erp-list-fulfillment-orders", "erp-list-settlements",
    "erp-create-settlement", "erp-create-cash-reconciliation", "erp-receive-purchase-order",
    "erp-update-fulfillment", "erp-transition-stock-transfer", "erp-post-stock-count",
  ]) assert.ok(runtime.includes(action), "missing action coverage: " + action);
  assert.ok(runtime.includes('runBranchList("P2P-BRANCH-SCOPE"'));
  assert.ok(runtime.includes('runBranchList("O2C-BRANCH-SCOPE"'));
  assert.ok(runtime.includes("FINANCE-MANAGER-DENY"));
  assert.ok(runtime.includes("FINANCE-OWN-TENANT-READ"));
  assert.ok(runtime.includes("FINANCE-FOREIGN-TENANT-DENY"));
  assert.ok(edge.includes('hasHQPermissionForTenant("finance",tenantId)'));
  assert.ok(edge.includes('q.in("tenant_id",financeTenantIds)'));
  assert.ok(permissions.includes('"erp-list-fulfillment-orders"'));
  assert.ok(permissions.includes('"erp-list-settlements"'));
  assert.ok(edge.includes("const TENANT_ISOLATION_RELEASED = false;"));
  assert.ok(edge.includes("shouldBlockTenantSensitiveAction(action, isPlatformOwner)"));
  assert.ok(runtime.includes("EXPECTED_CLOSED_GATE_HTTP_STATUS = 423"));
  assert.ok(runtime.includes("FINANCE-CREATE-SETTLEMENT-DENY"));
  assert.ok(runtime.includes("FINANCE-CREATE-CASH-DENY"));
  assert.ok(runtime.includes("noValidWritePayloadSent: true"));
  assert.ok(runtime.includes('targetRecordLookup: "NOT_REACHED_WHILE_GATE_CLOSED"'));
  assert.ok(runtime.includes('expectedMode === "gate-closed" ? "BLOCKED" : "PASS"'));
  assert.ok(runtime.includes('authorizationEvaluated: status !== "BLOCKED"'));
  assert.ok(runtime.includes('financeFixtureMissing ? "BLOCKED" : "FAIL"'));
  assert.ok(runtime.includes('item.probeId === "PREFLIGHT" && item.status === "FAIL"'));
  assert.ok(runtime.includes('status === "BLOCKED" ? 2 : 1'));
  assert.ok(runtime.includes("impossibleIdUsed: true"));
  assert.ok(runtime.includes("revokeLocalSession"));
  assert.ok(runtime.includes("secretValuesPrinted: false"));
});

test("protected Staging workflow supplies the existing Branch Manager and active QA Finance Controller identities", () => {
  assert.ok(workflow.includes("node tests/runtime/dlice-cross-module-negative-acceptance.mjs"));
  assert.ok(workflow.includes("STAGING_BRANCH_MANAGER_USER_ID"));
  const tenantStart = workflow.indexOf("  tenant-isolation:");
  const tenantEnd = workflow.indexOf("  migration-reconciliation:", tenantStart);
  const tenantJob = workflow.slice(tenantStart, tenantEnd);
  const crossModuleStart = workflow.indexOf("      - name: Execute read-only cross-module P2P, O2C and Finance boundary probes");
  const crossModuleEnd = workflow.indexOf("      - name: Summarize P01-P15", crossModuleStart);
  const crossModuleStep = workflow.slice(crossModuleStart, crossModuleEnd);
  assert.ok(tenantJob.includes("STAGING_FINANCE_USER_ID: ${{ secrets.STAGING_QA_FINANCE_CONTROLLER_USER_ID }}"));
  assert.ok(crossModuleStep.includes("STAGING_FINANCE_USER_ID: ${{ secrets.STAGING_QA_FINANCE_CONTROLLER_USER_ID }}"));
  assert.doesNotMatch(crossModuleStep, /STAGING_FINANCE_USER_ID: \\$\\{\\{ secrets\\.STAGING_FINANCE_USER_ID \\$\\}\\}/);
  assert.ok(runtime.includes('select: "user_id,role,is_active"'));
  assert.ok(runtime.includes('financeProfile.role !== "branch_worker"'));
  assert.ok(runtime.includes('select: "tenant_id,role,permissions,status"'));
  assert.ok(runtime.includes('m.role === "finance"'));
  assert.ok(runtime.includes('position?.is_head_office === true'));
  assert.doesNotMatch(runtime, /financeProfilePermissions/);
  assert.ok(workflow.includes("environment: staging"));
  assert.ok(workflow.includes("cross-module-negative-evidence.jsonl"));
  assert.ok(workflow.includes("CROSS_MODULE_EXIT_CODE"));
  assert.ok(workflow.includes("if: github.ref == 'refs/heads/staging'"));
  assert.ok(workflow.includes("environment: staging"));
  assert.ok(workflow.includes("cancel-in-progress: false"));
  const crossModuleJobStart = workflow.indexOf("  tenant-isolation:");
  const crossModuleJobEnd = workflow.indexOf("  migration-reconciliation:", crossModuleJobStart);
  const crossModuleJob = workflow.slice(crossModuleJobStart, crossModuleJobEnd);
  assert.ok(crossModuleJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(crossModuleJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.doesNotMatch(crossModuleJob, /refs\/heads\/(?:chore|fix|test)\//);
});
