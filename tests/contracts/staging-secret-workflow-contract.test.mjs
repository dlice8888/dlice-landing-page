import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const workflowPath = ".github/workflows/staging-tenant-isolation-acceptance.yml";
const workflow = readFileSync(workflowPath, "utf8");
const probe = readFileSync("tests/runtime/dlice-tenant-jwt-isolation.mjs", "utf8");
const edgeFunction = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");

test("legacy Tenant A/B authenticated workflow is removed from active workflow paths", () => {
  assert.equal(existsSync(".github/workflows/staging-auth-tenant-negative.yml"), false);
  assert.doesNotMatch(workflow, /TENANT_A|TENANT_B|qa_dlice_staging/);
  assert.match(workflow, /workflow_dispatch:/);
  const triggers = workflow.split(/^permissions:\s*$/m, 1)[0];
  const push = triggers.match(/^  push:\n([\s\S]*?)(?=^  [a-z_]+:|$)/m)?.[1] ?? "";
  assert.match(push, /branches: \[chore\/staging-role-account-identifiers, fix\/ui-layout-no-overlap-20261220\]/);
  assert.match(triggers, /pull_request:\n\s+branches: \[staging\]/);
  assert.match(workflow, /github.event.pull_request.head.ref == 'fix\/ui-layout-no-overlap-20261220'/);
  assert.doesNotMatch(push, /^\s*-\s*staging\s*$/m);
  assert.match(workflow, /^\s+environment:\s+staging\s*$/m);
  for (const id of ["STAGING_OWNER_USER_ID", "STAGING_RESELLER_USER_ID", "STAGING_BRANCH_MANAGER_USER_ID", "STAGING_CASHIER_USER_ID", "STAGING_FINANCE_USER_ID", "STAGING_IT_USER_ID"]) assert.match(workflow, new RegExp(id));
  assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
});

test("role-based P01-P09 requires distinct Owner, Branch Manager, and Auth-only IT identities", () => {
  assert.match(probe, /const ids=\{owner:process\.env\.STAGING_OWNER_USER_ID,reseller:process\.env\.STAGING_RESELLER_USER_ID,branchManager:process\.env\.STAGING_BRANCH_MANAGER_USER_ID,cashier:process\.env\.STAGING_CASHIER_USER_ID,finance:process\.env\.STAGING_FINANCE_USER_ID,it:process\.env\.STAGING_IT_USER_ID\}/);
  assert.match(probe, /new Set\(Object\.values\(ids\)\)\.size!==6/);
  assert.match(probe, /STAGING_IT_must_have_no_operational_profile/);
  assert.match(probe, /STAGING_IT_must_have_zero_memberships_and_branch_assignments/);
  assert.match(probe, /const specs=\[\["P01"[\s\S]*?"P09"/);
  assert.match(probe, /executed:status!=="BLOCKED"/);
  assert.match(probe, /status:ok\?"PASS":"FAIL"/);
  assert.match(edgeFunction, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edgeFunction, /const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});

test("role-based P01-P09 remains read-only and never repairs memberships or branch assignments", () => {
  assert.match(workflow, /Run read-only role-based P01-P09/);
  assert.match(probe, /No fixture repair, membership grant, branch assignment, or business-row mutation/);
  assert.doesNotMatch(probe, /insert\(|update\(|delete\(/i);
  assert.match(probe, /revokeLocalSession/);
});
