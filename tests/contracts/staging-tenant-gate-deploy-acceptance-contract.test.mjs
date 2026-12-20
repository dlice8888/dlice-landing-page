import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const workflow = await readFile(new URL(".github/workflows/staging-tenant-isolation-acceptance.yml", root), "utf8");
const procurement = await readFile(new URL("tests/staging/procurement-receiving-positive.mjs", root), "utf8");
const isolationProbe = await readFile(new URL("tests/runtime/dlice-tenant-jwt-isolation.mjs", root), "utf8");
const mutationPolicyAudit = await readFile(new URL(".github/workflows/staging-mutation-policy-audit.yml", root), "utf8");

test("P01-P09 is manual on staging and push-triggered only on the exact read-only QA candidate branch", () => {
  const triggers = workflow.slice(0, workflow.indexOf("permissions:"));
  assert.match(triggers, /workflow_dispatch:/);
  assert.match(triggers, /push:/);
  assert.match(triggers, /branches: \[chore\/staging-role-account-identifiers, fix\/ui-layout-no-overlap-20261220\]/);
  assert.match(triggers, /pull_request:\n\s+branches: \[staging\]/);
  assert.match(workflow, /github.event.pull_request.head.ref == 'fix\/ui-layout-no-overlap-20261220'/);
  const push = triggers.match(/^  push:\n([\s\S]*?)(?=^  [a-z_]+:|$)/m)?.[1] ?? "";
  assert.doesNotMatch(push, /branches:\s*\[[^\]]*\bstaging\b(?!-role-account-identifiers)[^\]]*\]/);
  assert.match(workflow, /refs\/heads\/staging/);
  assert.match(workflow, /refs\/heads\/chore\/staging-role-account-identifiers/);
  assert.match(workflow, /environment:\s*staging/);
  assert.match(workflow, /TENANT_ISOLATION_RELEASED = false/);
  assert.match(workflow, /PUBLIC_TENANT_ROUTING_RELEASED = false/);
  assert.match(workflow, /tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
  assert.doesNotMatch(workflow, /functions deploy dlice-orders|SUPABASE_ACCESS_TOKEN|repair.*fixture/i);
});

test("legacy fixture-repair mechanism is absent from the acceptance workflow", () => {
  assert.doesNotMatch(workflow, /repair.*fixture|CONFIRM_STAGING_TENANT_[A-Z]/i);
});

test("role identities replace legacy tenant-coded account aliases", () => {
  for (const identity of ["STAGING_OWNER_USER_ID", "STAGING_BRANCH_MANAGER_USER_ID", "STAGING_IT_USER_ID"]) {
    assert.ok(workflow.includes(identity));
  }
  assert.doesNotMatch(workflow, /STAGING_TENANT_[A-Z]_|QA-(?:DLICE|TENANT)-[A-Z]/);
});

test("procurement E2E resolves its active branch and item from role assignments", () => {
  assert.match(procurement, /resolveAssignedProcurementFixture/);
  assert.match(procurement, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(procurement, /STAGING_FINANCE_USER_ID/);
  assert.match(procurement, /branch_assignments/);
  assert.match(procurement, /job_positions/);
  assert.match(procurement, /tenant_memberships/);
  assert.match(procurement, /branch_inventory/);
  assert.match(procurement, /QA-DLICE-FLOUR/);
  assert.doesNotMatch(procurement, /90000000-0000-4000-8000-00000000000[12]|QA-(?:DLICE|TENANT)-[A-Z]\b|Tenant [A-Z]\b/);
});

test("P03 labels the IT identity correctly and proves the expected absence of an admin profile", () => {
  assert.match(isolationProbe, /role==="it"&&profile\.length!==0/);
  assert.match(isolationProbe, /IT Auth identity verified; no operational admin profile is expected/);
  assert.match(isolationProbe, /adminProfileCount:profile\.length,expectedAdminProfileCount:0/);
  assert.doesNotMatch(isolationProbe, /it Auth identity and profile verified/);
});

test("workflow policy audit distinguishes read-only P01-P09 from marker-gated procurement writes", () => {
  assert.match(mutationPolicyAudit, /assertReadOnlyTenantCandidate\(source\.tenant\)/);
  assert.match(mutationPolicyAudit, /assertCandidateMutationGated\("procurement"/);
  assert.match(mutationPolicyAudit, /\[run-procurement-positive-e2e\]/);
  assert.match(mutationPolicyAudit, /\[confirm_staging_mutations=true\]/);
  assert.match(mutationPolicyAudit, /assertManualOnly\("kds", source\.kds\)/);
});
