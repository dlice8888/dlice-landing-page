import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const runtime = await readFile(new URL("../../tests/runtime/dlice-cross-module-negative-acceptance.mjs", import.meta.url), "utf8");
const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const permissions = await readFile(new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url), "utf8");

test("cross-module runtime proves P2P, O2C and Finance tenant/branch boundaries", () => {
  for (const action of [
    "erp-list-purchase-orders", "erp-list-fulfillment-orders", "erp-list-settlements",
    "erp-create-settlement", "erp-create-cash-reconciliation", "erp-receive-purchase-order",
    "erp-update-fulfillment", "erp-transition-stock-transfer", "erp-post-stock-count",
  ]) assert.ok(runtime.includes(action), "missing action coverage: " + action);
  for (const probe of [
    "P2P-BRANCH-SCOPE", "O2C-BRANCH-SCOPE", "FINANCE-MANAGER-DENY",
    "FINANCE-OWN-TENANT-READ", "FINANCE-FOREIGN-TENANT-DENY",
    "FINANCE-CREATE-SETTLEMENT-DENY", "FINANCE-CREATE-CASH-DENY",
  ]) assert.ok(runtime.includes(probe), "missing probe: " + probe);
  assert.ok(runtime.includes("noValidWritePayloadSent: true"));
  assert.ok(runtime.includes("NOT_REACHED_WHILE_GATE_CLOSED"));
  assert.ok(runtime.includes("EXPECTED_CLOSED_GATE_HTTP_STATUS = 423"));
  assert.ok(runtime.includes("secretValuesPrinted: false"));
});

test("Edge permission map and tenant filters remain server-owned and fail-closed", () => {
  assert.ok(permissions.includes('"erp-list-fulfillment-orders"'));
  assert.ok(permissions.includes('"erp-list-settlements"'));
  assert.ok(edge.includes('hasHQPermissionForTenant("finance",tenantId)'));
  assert.ok(edge.includes('q.in("tenant_id",financeTenantIds)'));
  assert.ok(edge.includes("shouldBlockTenantSensitiveAction(action, isPlatformOwner)"));
  assert.ok(edge.includes("const TENANT_ISOLATION_RELEASED = false;"));
  assert.ok(edge.includes("const PUBLIC_TENANT_ROUTING_RELEASED = false;"));
});

test("cross-module probes execute only within the trusted Staging P01-P15 job", () => {
  assert.ok(workflow.includes("node tests/runtime/dlice-cross-module-negative-acceptance.mjs"));
  assert.ok(workflow.includes("STAGING_BRANCH_MANAGER_USER_ID"));
  assert.ok(workflow.includes("STAGING_FINANCE_USER_ID: ${{ secrets.STAGING_QA_FINANCE_CONTROLLER_USER_ID }}"));
  assert.ok(workflow.includes("cross-module-negative-evidence.jsonl"));
  const start = workflow.indexOf("  tenant-isolation:");
  const end = workflow.indexOf("  migration-reconciliation:", start);
  const job = workflow.slice(start, end);
  assert.ok(job.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(job.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(job.includes("environment: staging"));
  assert.doesNotMatch(job, /github\.event_name == 'push'|github\.event_name == 'pull_request'/);
});
