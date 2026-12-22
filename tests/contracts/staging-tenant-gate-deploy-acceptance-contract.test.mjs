import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const workflow = await readFile(new URL(".github/workflows/staging-tenant-isolation-acceptance.yml", root), "utf8");
const procurement = await readFile(new URL("tests/staging/procurement-receiving-positive.mjs", root), "utf8");
const isolationProbe = await readFile(new URL("tests/runtime/dlice-tenant-jwt-isolation.mjs", root), "utf8");
const mutationPolicyAudit = await readFile(new URL(".github/workflows/staging-mutation-policy-audit.yml", root), "utf8");

test("P01-P15 is manual-only on Staging or exact reviewed read-only QA candidate refs", () => {
  const triggers = workflow.slice(0, workflow.indexOf("permissions:"));
  assert.match(triggers, /workflow_dispatch:/);
  assert.doesNotMatch(triggers, /^\s+(?:push|pull_request|schedule):/m);
  assert.match(workflow, /refs\/heads\/staging/);
  assert.match(workflow, /refs\/heads\/chore\/staging-role-account-identifiers/);
  assert.match(workflow, /refs\/heads\/fix\/cross-module-423-blocked-and-pr-inventory-20261221/);
  assert.match(workflow, /refs\/heads\/test\/staging-role-authorization-probes-20261215/);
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
  assert.match(isolationProbe, /IT identity authenticated; absence of an operational profile is the expected least-privilege fixture/);
  assert.match(isolationProbe, /operationalProfilePresent:false/);
  assert.match(isolationProbe, /expectedOperationalProfilePresent:false/);
  assert.doesNotMatch(isolationProbe, /it Auth identity and profile verified/);
});

test("workflow policy audit distinguishes manual-only P01-P15 from manually confirmed procurement writes", () => {
  assert.match(mutationPolicyAudit, /assertReadOnlyTenantCandidate\(source\.tenant\)/);
  assert.match(mutationPolicyAudit, /manual-dispatch only/);
  assert.match(mutationPolicyAudit, /test\/staging-role-authorization-probes-20261215/);
  assert.match(mutationPolicyAudit, /assertCandidateMutationGated\("procurement", source\.procurement\)/);
  assert.doesNotMatch(mutationPolicyAudit, /candidateRunMarker|candidateConfirmationMarker/);
  assert.match(mutationPolicyAudit, /positive-path mutations require explicit manual Staging confirmation/);
  assert.match(mutationPolicyAudit, /assertManualOnly\("kds", source\.kds\)/);
});
