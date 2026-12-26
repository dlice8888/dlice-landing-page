import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const [kdsWorkflow, procurementWorkflow, kdsScript, procurementScript, authHelper, tenantWorkflow] =
  await Promise.all([
    ".github/workflows/dlice-master-staging-acceptance.yml",
    ".github/workflows/dlice-master-staging-acceptance.yml",
    "tests/staging/kds-pos-stock-positive.mjs",
    "tests/staging/procurement-receiving-positive.mjs",
    "tests/runtime/staging-passwordless-auth.mjs",
    ".github/workflows/dlice-master-staging-acceptance.yml",
  ].map((path) => readFile(new URL(path, root), "utf8")));

test("positive Staging workflows are explicit and branch-gated", () => {
  assert.match(kdsWorkflow, /workflow_dispatch:/);
  assert.match(kdsWorkflow, /confirm_staging_pos_mutations:/);
  assert.match(kdsWorkflow, /environment: staging/);
  assert.ok(kdsWorkflow.includes("refs/heads/staging"));
  const kdsStart = kdsWorkflow.indexOf("  cashier-pos-e6:");
  const kdsEnd = kdsWorkflow.indexOf("  owner-import:", kdsStart);
  const kdsJob = kdsWorkflow.slice(kdsStart, kdsEnd);
  assert.ok(kdsJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(kdsJob.includes("inputs.confirm_staging_pos_mutations == true"));

  assert.match(procurementWorkflow, /workflow_dispatch:/);
  assert.match(procurementWorkflow, /confirm_staging_procurement_mutations:/);
  assert.match(procurementWorkflow, /environment: staging/);
  assert.ok(procurementWorkflow.includes("refs/heads/staging"));
  const procurementStart = procurementWorkflow.indexOf("  procurement-positive-e2e:");
  const procurementEnd = procurementWorkflow.indexOf("  cashier-access-verification:", procurementStart);
  const procurementJob = procurementWorkflow.slice(procurementStart, procurementEnd);
  assert.ok(procurementJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(procurementJob.includes("inputs.confirm_staging_procurement_mutations == true"));
  assert.doesNotMatch(procurementWorkflow, /run-procurement-positive-e2e/);
  const workflowLines = procurementWorkflow.split("\n");
  const authenticatedE6Start = workflowLines.findIndex((line) => line === "  authenticated-e6:");
  let authenticatedE6End = authenticatedE6Start + 1;
  while (authenticatedE6End < workflowLines.length && !/^  [A-Za-z0-9_-]+:\s*$/.test(workflowLines[authenticatedE6End])) authenticatedE6End += 1;
  assert.ok(authenticatedE6Start >= 0 && authenticatedE6End > authenticatedE6Start);
  const authenticatedE6Job = workflowLines.slice(authenticatedE6Start, authenticatedE6End).join("\n");
  for (const forbidden of ["refs/heads/chore/", "head_commit.message", "confirm_staging_mutations=true"]) {
    assert.ok(!authenticatedE6Job.includes(forbidden), "legacy authenticated E6 bypass remains: " + forbidden);
  }
  assert.ok(procurementWorkflow.includes("https://higoadrzxnhzbbwhdbmh.supabase.co"));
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
  assert.ok(authHelper.includes("auth/v1/admin/generate_link"));
  assert.ok(authHelper.includes("auth/v1/verify"));
  assert.ok(authHelper.includes("auth/v1/logout?scope=local"));
  assert.doesNotMatch(authHelper, /createUser|updateUserById|password:/);
});

test("P01-P15 is manual-only on trusted Staging and protected from candidate branches", () => {
  assert.match(tenantWorkflow, /workflow_dispatch:/);
  const tenantStart = tenantWorkflow.indexOf("  tenant-isolation:");
  const tenantEnd = tenantWorkflow.indexOf("  migration-reconciliation:", tenantStart);
  const tenantJob = tenantWorkflow.slice(tenantStart, tenantEnd);
  assert.ok(tenantJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(tenantJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(tenantJob.includes("if: github.ref == 'refs/heads/staging'"));
  assert.ok(tenantWorkflow.includes("environment: staging"));
  assert.ok(tenantWorkflow.includes("cancel-in-progress: false"));
  assert.ok(tenantWorkflow.includes("Run read-only role-based P01-P15"));
});
