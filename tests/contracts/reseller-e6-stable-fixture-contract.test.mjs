import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const workflow = await readFile(new URL("../../.github/workflows/reseller-e6-staging.yml", import.meta.url), "utf8");
const runner = await readFile(new URL("../../scripts/qa/reseller-e6-staging-role-based.mjs", import.meta.url), "utf8");
const fixtures = await readFile(new URL("../../scripts/qa/reseller-e6-fixture-discovery.mjs", import.meta.url), "utf8");

test("Reseller E6 staging is manual-only, explicitly gated and staging-scoped", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_staging_mutations/);
  assert.match(workflow, /vars\.RESELLER_E6_FIXTURE_PROVISIONING_READY\s*==\s*'true'/);
  assert.doesNotMatch(workflow, /pull_request:|push:|schedule:/);
  assert.match(workflow, /environment:\s*staging/);
  assert.match(workflow, /reseller-e6-staging-role-based\.mjs/);
});

test("E6 runner discovers immutable IDs from canonical tenant, branch and job codes", () => {
  assert.match(fixtures, /slug=eq\.staging-reseller/);
  assert.match(fixtures, /slug=eq\.dlice-default/);
  assert.match(fixtures, /slug=eq\.staging-isolation/);
  assert.match(fixtures, /code=eq\.STAGING-RESELLER-01/);
  assert.match(fixtures, /code=eq\.DLC-HQ/);
  assert.match(fixtures, /code=eq\.STAGING-ISOLATION-01/);
  assert.match(fixtures, /code=eq\.cashier/);
  assert.match(fixtures, /code=eq\.finance_controller/);
  assert.doesNotMatch(runner, /aa712d6a-ffc5-44c5-a15b-11054b83b26c|a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a|90000000-0000-4000-8000-000000000004/);
  assert.doesNotMatch(runner, /financeClerkPositionId|branchManagerPositionId/);
});

test("E6 authentication uses existing identities and passwordless magic-link sessions", () => {
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_RESELLER_USER_ID/);
  assert.match(workflow, /STAGING_CASHIER_USER_ID/);
  assert.match(workflow, /STAGING_FINANCE_USER_ID/);
  assert.match(runner, /tokenForExistingUser/);
  assert.match(runner, /assertRoleIdsAreDistinct/);
  assert.match(runner, /STAGING_CASHIER_USER_ID/);
  assert.match(runner, /STAGING_FINANCE_USER_ID/);
  assert.doesNotMatch(workflow, /STAGING_(CASHIER|FINANCE)_(EMAIL|PASSWORD)/);
  assert.doesNotMatch(runner, /STAGING_(CASHIER|FINANCE)_(EMAIL|PASSWORD)/);
  assert.doesNotMatch(runner, /\/auth\/v1\/token\?grant_type=password/);
  assert.doesNotMatch(runner, /\/auth\/v1\/admin\/users/);
});

test("Cashier and Finance access is validated, never auto-granted by the E6 runner", () => {
  assert.match(runner, /Cashier membership must be POS-only|permissions, \["pos"\]/);
  assert.match(runner, /role, "cashier"/);
  assert.match(runner, /role, "branch_worker"/);
  assert.match(runner, /Finance membership must not be tenant_admin/);
  assert.match(runner, /role, "finance"/);
  assert.match(runner, /financeControllerPositionId/);
  assert.match(runner, /fixture\.internalHqBranchId/);
  assert.match(runner, /permissions, \["finance"\]/);
  assert.doesNotMatch(runner, /dlice_save_branch_assignment_audited|dlice_set_tenant_cashier_access_atomic|dlice_set_tenant_member_permissions_audited/);
});

test("Reseller identity is distinct and its channel access is authenticated", () => {
  assert.match(runner, /verifyResellerChannelAccess/);
  assert.match(runner, /erp-list-reseller-order-catalog/);
  assert.match(runner, /erp-list-reseller-sales-orders/);
  assert.match(runner, /tokenForExistingUser/);
  assert.match(runner, /revokeLocalSession/);
});
