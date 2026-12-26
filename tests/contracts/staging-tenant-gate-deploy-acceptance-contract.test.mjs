import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const workflow = await readFile(new URL(".github/workflows/dlice-master-staging-acceptance.yml", root), "utf8");
const procurement = await readFile(new URL("tests/staging/procurement-receiving-positive.mjs", root), "utf8");
const isolationProbe = await readFile(new URL("tests/runtime/dlice-tenant-jwt-isolation.mjs", root), "utf8");
const mutationPolicyAudit = await readFile(new URL("scripts/staging/mutation-policy-audit.mjs", root), "utf8");

test("P01-P15 is manual-only on trusted Staging and protected from candidate branches", () => {
  const triggers = workflow.slice(0, workflow.indexOf("permissions:"));
  const tenantStart = workflow.indexOf("  tenant-isolation:");
  const tenantEnd = workflow.indexOf("  migration-reconciliation:", tenantStart);
  const tenantJob = workflow.slice(tenantStart, tenantEnd);
  assert.match(triggers, /workflow_dispatch:/);
  assert.ok(tenantJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(tenantJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(workflow.includes("if: github.ref == 'refs/heads/staging'"));
  assert.doesNotMatch(tenantJob, /refs\/heads\/(?:chore|fix|test)\//);
  assert.match(workflow, /environment:\s*staging/);
  assert.match(workflow, /TENANT_ISOLATION_RELEASED = false/);
  assert.match(workflow, /PUBLIC_TENANT_ROUTING_RELEASED = false/);
  assert.match(workflow, /tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
  assert.doesNotMatch(tenantJob, /functions deploy dlice-orders|SUPABASE_ACCESS_TOKEN|repair.*fixture/i);
});

test("legacy fixture-repair mechanism is absent from the acceptance workflow", () => {
  assert.doesNotMatch(workflow, /repair.*fixture|CONFIRM_STAGING_TENANT_[A-Z]/i);
});

test("role identities replace legacy tenant-coded account aliases", () => {
  for (const identity of ["STAGING_OWNER_USER_ID", "STAGING_BRANCH_MANAGER_USER_ID", "STAGING_IT_USER_ID"]) {
    assert.ok(workflow.includes(identity));
  }
  assert.doesNotMatch(workflow, /STAGING_TENANT_[A-Z]_|QA-(?:DLICE|TENANT)-[A-Z]/);
});

test("procurement E2E resolves its active branch and item from role assignments", () => {
  assert.match(procurement, /resolveAssignedProcurementFixture/);
  assert.match(procurement, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(procurement, /STAGING_FINANCE_USER_ID/);
  assert.match(procurement, /branch_assignments/);
  assert.match(procurement, /job_positions/);
  assert.match(procurement, /tenant_memberships/);
  assert.match(procurement, /branch_inventory/);
  assert.match(procurement, /QA-DLICE-FLOUR/);
  assert.doesNotMatch(procurement, /90000000-0000-4000-8000-00000000000[12]|QA-(?:DLICE|TENANT)-[A-Z]\b|Tenant [A-Z]\b/);
});

test("P03 labels the IT identity correctly and proves the expected absence of an admin profile", () => {
  assert.match(isolationProbe, /role==="it"&&profile\.length!==0/);
  assert.match(isolationProbe, /IT identity authenticated; absence of an operational profile is the expected least-privilege fixture/);
  assert.match(isolationProbe, /operationalProfilePresent:false,expectedOperationalProfilePresent:false/);
  assert.doesNotMatch(isolationProbe, /it Auth identity and profile verified/);
});

test("workflow policy audit distinguishes read-only P01-P15 from manually confirmed procurement writes", () => {
  assert.match(mutationPolicyAudit, /const tenant = jobBlock\("tenant-isolation"\)/);
  assert.match(mutationPolicyAudit, /const mutationJobs = \[/);
  assert.match(mutationPolicyAudit, /\["procurement-positive-e2e", "confirm_staging_procurement_mutations"\]/);
  assert.match(mutationPolicyAudit, /github\.event_name == 'workflow_dispatch'/);
  assert.match(mutationPolicyAudit, /needs\.workflow-consolidation\.outputs\.complete == 'true'/);
  assert.match(mutationPolicyAudit, /needs\.tenant-isolation\.outputs\.acceptance_status == 'success'/);
  assert.match(mutationPolicyAudit, /positive-path and identity mutation jobs are manual Staging-only/);
});
