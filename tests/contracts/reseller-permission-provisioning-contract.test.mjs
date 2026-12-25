import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const runner = await readFile(new URL("../../scripts/qa/provision-reseller-permissions-staging.mjs", import.meta.url), "utf8");

test("reseller membership fixture provisioning is a separate manual Staging-only job", () => {
  assert.match(workflow, /confirm_reseller_permission_fixture/);
  assert.match(workflow, /provision-reseller-permission-fixture:[\s\S]*?github\.event_name == 'workflow_dispatch'/);
  assert.match(workflow, /provision-reseller-permission-fixture:[\s\S]*?inputs\.confirm_reseller_permission_fixture == true/);
  assert.match(workflow, /provision-reseller-permission-fixture:[\s\S]*?environment:\s*staging/);
  assert.match(workflow, /provision-reseller-permission-fixture:[\s\S]*?cancel-in-progress:\s*false/);
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_RESELLER_USER_ID/);
});

test("provisioner verifies exact existing identities, tenant, branch and current grants before mutation", () => {
  for (const value of [
    "https://higoadrzxnhzbbwhdbmh.supabase.co",
    "staging.reseller",
    "staging-reseller",
    "STAGING-RESELLER-01",
    "account_type",
    "branch_manager",
    "exactly_one_active_membership",
    "exactly_one_active_branch_assignment",
    "reseller_membership_has_unreviewed_permissions_refusing_overwrite",
  ]) assert.ok(runner.includes(value), "missing fixture guard: " + value);
  assert.match(runner, /priorPermissions\.length === 0[\s\S]*?priorPermissions\[0\] === "orders"/);
});

test("provisioner changes only tenant-scoped membership permissions through audited Owner RPC", () => {
  assert.match(runner, /dlice_set_tenant_member_permissions_audited/);
  assert.match(runner, /p_actor_user_id:\s*ownerId/);
  assert.match(runner, /p_target_user_id:\s*resellerId/);
  assert.match(runner, /p_permissions:\s*\["orders"\]/);
  assert.match(runner, /ownerAuth\.app_metadata\?\.platform_owner,\s*true/);
  assert.match(runner, /reseller_permission_audit_event_missing/);
  assert.match(runner, /reseller_membership_permission_postcheck_failed/);
  assert.doesNotMatch(runner, /\.from\(["']tenant_memberships["']\)\.(?:update|insert|upsert|delete)/);
  assert.doesNotMatch(runner, /auth\/v1\/admin\/users[^\\n]*(?:POST|PUT|DELETE)/);
});
