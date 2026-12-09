import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const archivedWorkflowPath = "docs/legacy-staging-artifacts/staging-p0-http-tenant-a-b.yml";
const archivedRunnerPath = "docs/legacy-staging-artifacts/run-p0-with-login-tenant-a-b.mjs";

test("legacy Tenant A/B P0 HTTP workflow is archived and cannot be dispatched", () => {
  assert.equal(existsSync(".github/workflows/staging-p0-http.yml"), false);
  assert.equal(existsSync(archivedWorkflowPath), true);
  assert.equal(existsSync(archivedRunnerPath), true);

  const archivedWorkflow = readFileSync(archivedWorkflowPath, "utf8");
  assert.match(archivedWorkflow, /^name:\s*Staging P0 HTTP security/m);
  assert.match(archivedWorkflow, /qa_dlice_staging_branch_a/);
  assert.match(archivedWorkflow, /TEST_BRANCH_B_ID/);

  const activeWorkflows = [
    ".github/workflows/staging-role-identity-provisioning.yml",
    ".github/workflows/staging-provision-it-identity.yml",
    ".github/workflows/staging-p01-p09.yml",
  ].filter(existsSync);
  for (const path of activeWorkflows) {
    const source = readFileSync(path, "utf8");
    assert.doesNotMatch(source, /qa_dlice_staging_branch_a|TEST_BRANCH_B_ID/);
  }
});

test("archived legacy workflow is documentation only, not a current acceptance path", () => {
  const archiveReadme = readFileSync("docs/legacy-staging-artifacts/README.md", "utf8");
  assert.match(archiveReadme, /archived/i);
  assert.match(archiveReadme, /role-based.*P01.P09/i);
  assert.match(archiveReadme, /BLOCKED/i);
  assert.doesNotMatch(archiveReadme, /dispatch this workflow/i);
});
