import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const [kdsWorkflow, procurementWorkflow, kdsScript, procurementScript, authHelper, tenantWorkflow] =
  await Promise.all([
    ".github/workflows/staging-kds-pos-stock-positive-e2e.yml",
    ".github/workflows/staging-procurement-positive-e2e.yml",
    "tests/staging/kds-pos-stock-positive.mjs",
    "tests/staging/procurement-receiving-positive.mjs",
    "tests/runtime/staging-passwordless-auth.mjs",
    ".github/workflows/staging-tenant-isolation-acceptance.yml",
  ].map((path) => readFile(new URL(path, root), "utf8")));

test("positive Staging workflows are explicit and branch-gated", () => {
  assert.match(kdsWorkflow, /workflow_dispatch:/);
  assert.match(kdsWorkflow, /confirm_staging_mutations:/);
  assert.match(kdsWorkflow, /environment: staging/);
  assert.match(kdsWorkflow, /refs\\/heads\\/staging/);
  assert.doesNotMatch(kdsWorkflow, /^  push:/m);

  assert.match(procurementWorkflow, /workflow_dispatch:/);
  assert.match(procurementWorkflow, /confirm_staging_mutations:/);
  assert.match(procurementWorkflow, /environment: staging/);
  assert.match(procurementWorkflow, /refs\\/heads\\/staging/);
  assert.match(procurementWorkflow, /refs\\/heads\\/chore\\/staging-role-account-identifiers/);
  assert.match(procurementWorkflow, /\\[run-procurement-positive-e2e\\]/);
  assert.match(procurementWorkflow, /\\[confirm_staging_mutations=true\\]/);
  assert.match(procurementWorkflow, /https:\\/\\/higoadrzxnhzbbwhdbmh\\.supabase\\.co/);
  assert.match(procurementWorkflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY:/);
  assert.doesNotMatch(procurementWorkflow, /STAGING_TEST_OWNER_(?:USERNAME|PASSWORD)/);
});

test("positive E2E uses existing Auth identities via one-time magic links", () => {
  for (const source of [kdsScript, procurementScript]) {
    assert.match(source, /tokenForExistingUser/);
    assert.match(source, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
    assert.doesNotMatch(source, /grant_type=password/);
  }
  assert.match(procurementScript, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.doesNotMatch(procurementScript, /STAGING_TENANT_[AB]_USER_ID/);
  assert.match(procurementWorkflow, /STAGING_BRANCH_MANAGER_USER_ID/);
});

test("Finance and Branch Manager are distinct workflow identities", () => {
  assert.match(procurementScript, /STAGING_FINANCE_USER_ID/);
  assert.match(procurementWorkflow, /STAGING_FINANCE_USER_ID/);
});

test("passwordless helper never creates or mutates Auth users", () => {
  assert.match(authHelper, /auth\\/v1\\/admin\\/generate_link/);
  assert.match(authHelper, /auth\\/v1\\/verify/);
  assert.match(authHelper, /auth\\/v1\\/logout\\?scope=local/);
  assert.doesNotMatch(authHelper, /createUser|updateUserById|password:/);
});

test("P01-P09 is manual on Staging and push-triggered only on the exact read-only QA branch", () => {
  assert.match(tenantWorkflow, /workflow_dispatch:/);
  assert.match(tenantWorkflow, /^  push:/m);
  assert.match(tenantWorkflow, /branches: \\[chore\\/staging-role-account-identifiers\\]/);
  assert.doesNotMatch(tenantWorkflow, /branches:\\s*\\[[^\\]]*\\bstaging\\b(?!-role-account-identifiers)[^\\]]*\\]/);
  assert.match(tenantWorkflow, /refs\\/heads\\/staging/);
  assert.match(tenantWorkflow, /refs\\/heads\\/chore\\/staging-role-account-identifiers/);
});
