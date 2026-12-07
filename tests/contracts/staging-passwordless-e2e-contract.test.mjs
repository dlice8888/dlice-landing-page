import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const [kdsWorkflow, procurementWorkflow, kdsScript, procurementScript, authHelper, tenantWorkflow] = await Promise.all([
  readFile(new URL(".github/workflows/staging-kds-pos-stock-positive-e2e.yml", root), "utf8"),
  readFile(new URL(".github/workflows/staging-procurement-positive-e2e.yml", root), "utf8"),
  readFile(new URL("tests/staging/kds-pos-stock-positive.mjs", root), "utf8"),
  readFile(new URL("tests/staging/procurement-receiving-positive.mjs", root), "utf8"),
  readFile(new URL("tests/runtime/staging-passwordless-auth.mjs", root), "utf8"),
  readFile(new URL(".github/workflows/staging-tenant-isolation-acceptance.yml", root), "utf8"),
]);

test("positive-path staging workflows require explicit staging-only manual mutation confirmation", () => {
  for (const workflow of [kdsWorkflow, procurementWorkflow]) {
    assert.match(workflow, /workflow_dispatch:/);
    assert.match(workflow, /confirm_staging_mutations:/);
    assert.match(workflow, /environment: staging/);
    assert.match(workflow, /refs\/heads\/staging/);
    assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY:/);
    assert.doesNotMatch(workflow, /STAGING_TEST_OWNER_(?:USERNAME|PASSWORD)/);
    assert.doesNotMatch(workflow, /STAGING_TEST_BRANCH_A_(?:USERNAME|PASSWORD)/);
  }
  assert.doesNotMatch(procurementWorkflow, /feat\/staging-kds-offline-tenant/);
});

test("E2E scripts authenticate only pre-existing Auth identities via one-time magic links", () => {
  for (const script of [kdsScript, procurementScript]) {
    assert.match(script, /tokenForExistingUser/);
    assert.match(script, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
    assert.doesNotMatch(script, /grant_type=password/);
    assert.doesNotMatch(script, /STAGING_TEST_OWNER_(?:USERNAME|PASSWORD)/);
    assert.doesNotMatch(script, /STAGING_TEST_BRANCH_A_(?:USERNAME|PASSWORD)/);
  }
  assert.match(procurementScript, /STAGING_TENANT_B_USER_ID/);
  assert.match(procurementScript, /STAGING_TENANT_B_OWNER1_USER_ID/);
  assert.match(procurementScript, /STAGING_TENANT_B_OWNER2_USER_ID/);
  assert.match(procurementScript, /erp-create-purchase-order-approval-policy/);
  assert.match(procurementScript, /erp-approve-purchase-order-approval-policy/);
  assert.match(procurementScript, /policyInput,[\s\S]*?managerToken, 403/);
  assert.match(procurementScript, /policy_id: approvalPolicyId,[\s\S]*?ownerOneToken, 403/);
  assert.match(procurementScript, /approvedPolicy\?\.created_by, approvedPolicy\?\.approved_by/);
  assert.match(procurementWorkflow, /STAGING_TENANT_B_USER_ID:\s*\$\{\{\s*secrets\.STAGING_TENANT_B_USER_ID\s*\}\}/);
  assert.match(procurementWorkflow, /STAGING_TENANT_B_OWNER1_USER_ID:\s*\$\{\{\s*secrets\.STAGING_TENANT_B_OWNER1_USER_ID\s*\}\}/);
  assert.match(procurementWorkflow, /STAGING_TENANT_B_OWNER2_USER_ID:\s*\$\{\{\s*secrets\.STAGING_TENANT_B_OWNER2_USER_ID\s*\}\}/);
  for (const key of ["STAGING_TENANT_B_OWNER1_USER_ID", "STAGING_TENANT_B_OWNER2_USER_ID"]) {
    const wired = `${key}: ${"${{ secrets."}${key}${" }}"}`;
    assert.equal(procurementWorkflow.split(wired).length - 1, 2, `${key} must be passed to preflight and E2E steps`);
    assert.match(procurementWorkflow, new RegExp(`for key in [^\\n]*${key}`));
  }
});

test("procurement acceptance uses four distinct Tenant B and Finance identities and revokes all sessions", () => {
  assert.ok(procurementScript.includes('const branchId = "90000000-0000-4000-8000-000000000002"; // QA-DLICE-B'));
  assert.ok(procurementScript.includes("new Set(identityIds).size !== identityIds.length"));
  assert.ok(procurementScript.includes("[ownerOneToken, ownerTwoToken, managerToken, financeToken]"));
  assert.ok(procurementWorkflow.includes("STAGING_FINANCE_USER_ID: ${{ secrets.STAGING_FINANCE_USER_ID }}"));
});

test("passwordless helper uses Admin lookup + generate_link + verify without creating or mutating accounts", () => {
  assert.match(authHelper, /auth\/v1\/admin\/users/);
  assert.match(authHelper, /auth\/v1\/admin\/generate_link/);
  assert.match(authHelper, /type:\s*["']magiclink["']/);
  assert.match(authHelper, /auth\/v1\/verify/);
  assert.match(authHelper, /serviceRoleHeaders/);
  assert.match(authHelper, /email_confirmed_at/);
  assert.doesNotMatch(authHelper, /admin\/users["']?\s*,\s*\{/);
  assert.doesNotMatch(authHelper, /updateUserById|createUser|password:/);
  assert.doesNotMatch(authHelper, /console\.(?:log|info|warn|error).*?(?:token|email|secret|key)/i);
});


test("P01-P09 acceptance is manual-only and restricted to the trusted staging ref", () => {
  assert.doesNotMatch(tenantWorkflow, /^  push:/m);
  assert.match(tenantWorkflow, /workflow_dispatch:/);
  assert.match(tenantWorkflow, /github\.ref\s*==\s*'refs\/heads\/staging'/);
});
