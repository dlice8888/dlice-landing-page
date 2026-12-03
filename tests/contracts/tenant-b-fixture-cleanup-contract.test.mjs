import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const [workflow, script] = await Promise.all([
  readFile(new URL(".github/workflows/staging-tenant-b-fixture-cleanup.yml", root), "utf8"),
  readFile(new URL("scripts/qa/cleanup-tenant-b-extra-membership.mjs", root), "utf8"),
]);

test("Tenant B fixture cleanup is manual, staging-only, and exact-confirmation gated", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /inputs\.confirm_cleanup == 'REVOKE_ONLY_QA_RESELLER_E6_MEMBERSHIP'/);
  assert.match(workflow, /environment: staging/);
  assert.doesNotMatch(workflow, /^\s+push:/m);
  assert.doesNotMatch(workflow, /production/i);
});

test("cleanup requires exact Owner, Tenant B and extra Reseller tenant identity", () => {
  for (const name of [
    "STAGING_PLATFORM_OWNER_USER_ID",
    "STAGING_TENANT_B_AMBIGUOUS_USER_ID",
    "STAGING_TENANT_B_TENANT_ID",
    "STAGING_TENANT_B_EXTRA_TENANT_ID",
  ]) assert.ok(script.includes(name));
  assert.match(script, /owner\.app_metadata\?\.platform_owner === true/);
  assert.match(script, /tenantB\?\.slug === "dlice-qa-isolation-b"/);
  assert.match(script, /extraTenant\?\.slug === "qa-reseller-e6-20261130"/);
  assert.match(script, /active\.length === \(extra\.status === "active" \? 2 : 1\)/);
  assert.match(script, /extra\.permissions\.length === 0/);
});

test("cleanup calls only the audited tenant-scoped revoke RPC and verifies preservation plus audit", () => {
  assert.match(script, /if \(extra\.status === "active"\)/);
  assert.match(script, /dlice_revoke_tenant_membership_audited/);
  assert.match(script, /p_tenant_id: extraTenantId/);
  assert.match(script, /p_target_user_id: targetUserId/);
  assert.match(script, /stillTenantB\?\.status === "active"/);
  assert.match(script, /revokedExtra\?\.status === "revoked"/);
  assert.match(script, /revokedExtra\.permissions\) === "\[\]"/);
  assert.match(script, /tenant_membership_revoked/);
  assert.match(script, /entity_id=eq\.\$\{extraTenantId\}%3A\$\{targetUserId\}/);
  assert.match(script, /branch_assignments\?select=id,branch_id,user_id,employment_status/);
  assert.match(script, /extra_tenant_assignment_not_retired/);
  assert.match(script, /tenant_b_assignment_state_changed/);
  assert.match(workflow, /STAGING_TENANT_B_AMBIGUOUS_USER_ID:\\s*\\$\\{\\{\\s*secrets\\.STAGING_TENANT_B_AMBIGUOUS_USER_ID\\s*\\}\\}/);
  assert.doesNotMatch(workflow, /STAGING_TENANT_B_USER_ID/);
  assert.match(script, /beforeTenantBStatuses\.get\(row\.id\) === row\.employment_status/);
  assert.doesNotMatch(script, /auth\/v1\/admin\/users["']?\s*,\s*\{/);
  assert.doesNotMatch(script, /createUser|updateUserById|grant_type=password/);
  assert.doesNotMatch(script, /\.from\(["']tenant_memberships["']\)\.update/);
});
