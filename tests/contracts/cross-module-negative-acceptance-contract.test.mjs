import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { readFileSync } from "node:fs";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const probe=await readFile("tests/runtime/dlice-tenant-jwt-isolation.mjs","utf8");
const edge=await readFile("supabase/functions/dlice-orders/index.ts","utf8");
function block(id,next){const s=workflow.indexOf("  "+id+":");assert.ok(s>=0,"missing job "+id);const e=next?workflow.indexOf("  "+next+":",s+1):workflow.length;assert.ok(e>s);return workflow.slice(s,e);}
const tenant=block("tenant-isolation","migration-reconciliation");
test("P01-P15 executes only by trusted Staging manual dispatch",()=>{
 assert.match(tenant,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(tenant,/github\.event_name == 'workflow_dispatch'/);
 assert.match(tenant,/environment:\s*staging/);
 assert.match(tenant,/tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
 assert.doesNotMatch(tenant,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);
});
test("P01-P15 remains read-only with both release gates closed",()=>{
 assert.match(probe,/No fixture repair, membership grant, branch assignment, or business-row mutation/);
 assert.doesNotMatch(probe,/insert\(|update\(|delete\(/i);
 assert.match(edge,/const TENANT_ISOLATION_RELEASED = false;/);
 assert.match(edge,/const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
 assert.match(probe,/STAGING_IT_must_have_no_operational_profile/);
 assert.match(probe,/STAGING_IT_must_have_zero_memberships_and_branch_assignments/);
});

// Restored from omnibus #481: protected read-only P2P/O2C/Finance probes and QA identity wiring.
const crossRuntime = readFileSync("tests/crossRuntime/dlice-cross-module-negative-acceptance.mjs", "utf8");
const crossWorkflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const crossEdge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const crossPermissions = readFileSync("supabase/functions/dlice-orders/tenant-crossPermissions.ts", "utf8");

test("cross-module read acceptance proves P2P, O2C and Finance tenant boundaries", () => {
  for (const action of [
    "erp-list-purchase-orders", "erp-list-fulfillment-orders", "erp-list-settlements",
    "erp-create-settlement", "erp-create-cash-reconciliation", "erp-receive-purchase-order",
    "erp-update-fulfillment", "erp-transition-stock-transfer", "erp-post-stock-count",
  ]) assert.ok(crossRuntime.includes(action), "missing action coverage: " + action);
  assert.ok(crossRuntime.includes('runBranchList("P2P-BRANCH-SCOPE"'));
  assert.ok(crossRuntime.includes('runBranchList("O2C-BRANCH-SCOPE"'));
  assert.ok(crossRuntime.includes("FINANCE-MANAGER-DENY"));
  assert.ok(crossRuntime.includes("FINANCE-OWN-TENANT-READ"));
  assert.ok(crossRuntime.includes("FINANCE-FOREIGN-TENANT-DENY"));
  assert.ok(crossEdge.includes('hasHQPermissionForTenant("finance",tenantId)'));
  assert.ok(crossEdge.includes('q.in("tenant_id",financeTenantIds)'));
  assert.ok(crossPermissions.includes('"erp-list-fulfillment-orders"'));
  assert.ok(crossPermissions.includes('"erp-list-settlements"'));
  assert.ok(crossEdge.includes("const TENANT_ISOLATION_RELEASED = false;"));
  assert.ok(crossEdge.includes("shouldBlockTenantSensitiveAction(action, isPlatformOwner)"));
  assert.ok(crossRuntime.includes("EXPECTED_CLOSED_GATE_HTTP_STATUS = 423"));
  assert.ok(crossRuntime.includes("FINANCE-CREATE-SETTLEMENT-DENY"));
  assert.ok(crossRuntime.includes("FINANCE-CREATE-CASH-DENY"));
  assert.ok(crossRuntime.includes("noValidWritePayloadSent: true"));
  assert.ok(crossRuntime.includes('targetRecordLookup: "NOT_REACHED_WHILE_GATE_CLOSED"'));
  assert.ok(crossRuntime.includes('expectedMode === "gate-closed" ? "BLOCKED" : "PASS"'));
  assert.ok(crossRuntime.includes('authorizationEvaluated: status !== "BLOCKED"'));
  assert.ok(crossRuntime.includes('financeFixtureMissing ? "BLOCKED" : "FAIL"'));
  assert.ok(crossRuntime.includes('item.probeId === "PREFLIGHT" && item.status === "FAIL"'));
  assert.ok(crossRuntime.includes('status === "BLOCKED" ? 2 : 1'));
  assert.ok(crossRuntime.includes("impossibleIdUsed: true"));
  assert.ok(crossRuntime.includes("revokeLocalSession"));
  assert.ok(crossRuntime.includes("secretValuesPrinted: false"));
});

test("protected Staging crossWorkflow supplies the existing Branch Manager and active QA Finance Controller identities", () => {
  assert.ok(crossWorkflow.includes("node tests/crossRuntime/dlice-cross-module-negative-acceptance.mjs"));
  assert.ok(crossWorkflow.includes("STAGING_BRANCH_MANAGER_USER_ID"));
  const tenantStart = crossWorkflow.indexOf("  tenant-isolation:");
  const tenantEnd = crossWorkflow.indexOf("  migration-reconciliation:", tenantStart);
  const tenantJob = crossWorkflow.slice(tenantStart, tenantEnd);
  const crossModuleStart = crossWorkflow.indexOf("      - name: Execute read-only cross-module P2P, O2C and Finance boundary probes");
  const crossModuleEnd = crossWorkflow.indexOf("      - name: Summarize P01-P15", crossModuleStart);
  const crossModuleStep = crossWorkflow.slice(crossModuleStart, crossModuleEnd);
  assert.ok(tenantJob.includes("STAGING_FINANCE_USER_ID: ${{ secrets.STAGING_QA_FINANCE_CONTROLLER_USER_ID }}"));
  assert.ok(crossModuleStep.includes("STAGING_FINANCE_USER_ID: ${{ secrets.STAGING_QA_FINANCE_CONTROLLER_USER_ID }}"));
  assert.doesNotMatch(crossModuleStep, /STAGING_FINANCE_USER_ID: \\$\\{\\{ secrets\\.STAGING_FINANCE_USER_ID \\$\\}\\}/);
  assert.ok(crossRuntime.includes('select: "user_id,role,is_active"'));
  assert.ok(crossRuntime.includes('financeProfile.role !== "branch_worker"'));
  assert.ok(crossRuntime.includes('select: "tenant_id,role,crossPermissions,status"'));
  assert.ok(crossRuntime.includes('m.role === "finance"'));
  assert.ok(crossRuntime.includes('position?.is_head_office === true'));
  assert.doesNotMatch(crossRuntime, /financeProfilePermissions/);
  assert.ok(crossWorkflow.includes("environment: staging"));
  assert.ok(crossWorkflow.includes("cross-module-negative-evidence.jsonl"));
  assert.ok(crossWorkflow.includes("CROSS_MODULE_EXIT_CODE"));
  assert.ok(crossWorkflow.includes("if: github.ref == 'refs/heads/staging'"));
  assert.ok(crossWorkflow.includes("environment: staging"));
  assert.ok(crossWorkflow.includes("cancel-in-progress: false"));
  const crossModuleJobStart = crossWorkflow.indexOf("  tenant-isolation:");
  const crossModuleJobEnd = crossWorkflow.indexOf("  migration-reconciliation:", crossModuleJobStart);
  const crossModuleJob = crossWorkflow.slice(crossModuleJobStart, crossModuleJobEnd);
  assert.ok(crossModuleJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(crossModuleJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.doesNotMatch(crossModuleJob, /refs\/heads\/(?:chore|fix|test)\//);
});
