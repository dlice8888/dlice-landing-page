import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const script = await readFile(new URL("../staging/provision-it-auth-only.mjs", import.meta.url), "utf8");

test("IT identity provisioning is manual, staging-only, and explicitly confirmed", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_create_it_identity:[\s\S]*?default: false/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /inputs\.confirm_create_it_identity == true/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /STAGING_IT_IDENTITY_EMAIL/);
  const start = workflow.indexOf("  staging-it-identity-provisioning:");
  const end = workflow.indexOf("  owner-auth-repair:", start);
  const job = workflow.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.doesNotMatch(job, /production/i);
  assert.match(job, /github\.event_name == 'workflow_dispatch'/);
  assert.match(job, /github\.ref == 'refs\/heads\/staging'/);
});

test("STAGING_IT is created through Supabase Auth Admin with a boolean non-owner claim", () => {
  assert.match(script, /auth\/v1\/admin/);
  assert.match(script, /authAdmin\("users\?page=1&per_page=1000"/);
  assert.match(script, /authAdmin\("users",\s*\{\s*method: "POST"/);
  assert.match(script, /method: "POST"/);
  assert.match(script, /email_confirm: true/);
  assert.match(script, /username: "STAGING_IT"/);
  assert.match(script, /platform_owner: false/);
  assert.match(script, /typeof user\.app_metadata\?\.platform_owner/);
  assert.match(script, /user\.app_metadata\.platform_owner, false/);
  assert.doesNotMatch(script, /password\s*:/i);
});

test("STAGING_IT has no operational profile, membership, or branch assignment", () => {
  assert.match(script, /readRows\("admin_profiles"/);
  assert.match(script, /readRows\("tenant_memberships"/);
  assert.match(script, /readRows\("branch_assignments"/);
  assert.match(script, /profiles\.length, 0/);
  assert.match(script, /memberships\.length, 0/);
  assert.match(script, /assignments\.length, 0/);
  assert.doesNotMatch(script, /\.from\("admin_profiles"\)\.insert|\.from\("tenant_memberships"\)\.insert|\.from\("branch_assignments"\)\.insert/i);
});
