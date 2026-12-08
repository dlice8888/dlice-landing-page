import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const workflow = await readFile(
  new URL(".github/workflows/staging-tenant-isolation-acceptance.yml", root),
  "utf8",
);
const repair = await readFile(
  new URL("scripts/qa/repair-tenant-isolation-b-fixture.mjs", root),
  "utf8",
);

test("tenant gate deployment and acceptance require an explicit staging-only dispatch", () => {
  const triggers = workflow.slice(0, workflow.indexOf("permissions:"));
  assert.match(triggers, /workflow_dispatch:/);
  assert.doesNotMatch(triggers, /push:|pull_request:/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /environment:\s*staging/);
  assert.match(workflow, /Require trusted staging ref/);
  assert.match(workflow, /SUPABASE_ACCESS_TOKEN:\s*\$\{\{\s*secrets\.SUPABASE_ACCESS_TOKEN\s*\}\}/);
  assert.match(workflow, /higoadrzxnhzbbwhdbmh/);
  assert.match(workflow, /TENANT_ISOLATION_RELEASED = false/);
  assert.match(workflow, /PUBLIC_TENANT_ROUTING_RELEASED = false/);
  assert.match(workflow, /functions deploy dlice-orders/);
  assert.match(workflow, /--no-verify-jwt/);
  assert.match(workflow, /tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
  assert.ok(
    workflow.indexOf("repair-tenant-isolation-b-fixture.mjs") <
      workflow.indexOf("functions deploy dlice-orders"),
  );
  assert.ok(
    workflow.indexOf("functions deploy dlice-orders") <
      workflow.indexOf("dlice-tenant-jwt-isolation.mjs"),
  );
  assert.doesNotMatch(workflow, /production/i);
});

test("fixture repair changes only existing Tenant B permissions and branch assignment via audited RPCs", () => {
  for (const required of [
    "STAGING_SUPABASE_URL",
    "STAGING_SUPABASE_SERVICE_ROLE_KEY",
    "STAGING_PLATFORM_OWNER_USER_ID",
    "STAGING_TENANT_A_USER_ID",
    "STAGING_TENANT_B_USER_ID",
    "QA-DLICE-A",
    "QA-TENANT-B",
    "branch_manager",
    "sales_admin",
    "tenant_a_permission_fixture_mismatch",
    "dlice_activate_branch_manager_sales_admin_audited",
    "dlice_set_tenant_member_permissions_audited",
    "dlice_save_branch_assignment_audited",
    "tenant_member_permissions_updated",
    "activate_branch_manager_sales_admin",
    "erp_assign_job_position",
    "profileChangeAudited",
    "secretValuesPrinted: false",
    "userIdsPrinted: false",
    "tenantIdsPrinted: false",
  ]) {
    assert.ok(repair.includes(required), `fixture repair must include ${required}`);
  }
  assert.match(repair, /CONFIRM_STAGING_TENANT_B_FIXTURE/);
  assert.match(repair, /REPAIR_ONLY_EXISTING_QA_TENANT_B_FIXTURE/);
  assert.match(repair, /tenant_b_membership_must_already_be_active/);
  assert.match(repair, /target_profile_must_be_existing_non_owner/);
  assert.doesNotMatch(repair, /\.from\(["']tenant_memberships["']\)\.update/);
  assert.doesNotMatch(repair, /\.from\(["']branch_assignments["']\)\.(?:insert|update|delete)/);
  assert.doesNotMatch(repair, /\.from\(["']admin_profiles["']\)\.update/);
  assert.doesNotMatch(repair, /createUser|updateUserById|auth\/v1\/admin\/users["']?\s*,\s*\{/);
  assert.doesNotMatch(repair, /console\.(?:log|error)\([^)]*(?:serviceRoleKey|access_token|permissionsA|permissionsB)/);
});
