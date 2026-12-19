import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const [workflow,procurement,edge] = await Promise.all([
  ".github/workflows/staging-tenant-isolation-acceptance.yml",
  "tests/staging/procurement-receiving-positive.mjs",
  "supabase/functions/dlice-orders/index.ts",
].map(p => readFile(new URL(p, root), "utf8")));

test("P01-P09 is manual, read-only, and restricted to the trusted staging branch", () => {
  const triggers = workflow.slice(0, workflow.indexOf("permissions:"));
  assert.match(triggers,/workflow_dispatch:/);
  assert.doesNotMatch(triggers,/push:|pull_request:/);
  assert.match(workflow,/id-token: write/);
  assert.match(workflow,/if: github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow,/environment:\s*staging/);
  assert.match(workflow,/ACTIONS_ID_TOKEN_REQUEST_URL/);
  assert.match(workflow,/staging-tenant-session/);
  assert.match(workflow,/tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
  assert.doesNotMatch(workflow,/STAGING_SUPABASE_SERVICE_ROLE_KEY|SUPABASE_ACCESS_TOKEN|repair.*fixture/i);
  assert.match(edge,/const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge,/const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});
test("legacy fixture repair mechanism is absent from acceptance workflow", () => {
  assert.doesNotMatch(workflow,/repair.*fixture|CONFIRM_STAGING_TENANT_[A-Z]/i);
});
test("OIDC workflow uses the two named tenant fixture slots without treating Tenant B as a reseller", () => {
  assert.match(workflow,/STAGING_TENANT_A_BRANCH_CODE:\s*QA-DLICE-A/);
  assert.match(workflow,/STAGING_TENANT_B_BRANCH_CODE:\s*QA-TENANT-B/);
  assert.match(workflow,/STAGING_TENANT_%s_ACCESS_TOKEN=%s/);
  assert.doesNotMatch(workflow,/STAGING_OWNER_USER_ID|STAGING_RESELLER_USER_ID|STAGING_BRANCH_MANAGER_USER_ID|STAGING_FINANCE_USER_ID/);
  assert.doesNotMatch(workflow,/USERNAME|PASSWORD/);
});
test("procurement E2E resolves its active branch and item from role assignments", () => {
  assert.match(procurement,/resolveAssignedProcurementFixture/);
  assert.match(procurement,/STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(procurement,/STAGING_FINANCE_USER_ID/);
  assert.match(procurement,/branch_assignments/);
  assert.match(procurement,/job_positions/);
  assert.match(procurement,/tenant_memberships/);
  assert.match(procurement,/branch_inventory/);
  assert.match(procurement,/QA-DLICE-FLOUR/);
  assert.doesNotMatch(procurement,/90000000-0000-4000-8000-00000000000[12]|QA-(?:DLICE|TENANT)-[A-Z]\b|Tenant [A-Z]\b/);
});
