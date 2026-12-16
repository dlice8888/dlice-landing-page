import assert from "node:assert/strict";
import { access, readFile, readdir } from "node:fs/promises";
import test from "node:test";
import path from "node:path";

const root = process.cwd();
const activeRoots = ["tests/staging", "tests/runtime", ".github/workflows", "scripts/qa"];
const retiredPaths = [
  "tests/staging/bootstrap-qa-accounts.mjs",
  "tests/staging/tenant-isolation-existing-identity.mjs",
  "scripts/qa/cleanup-tenant-b-extra-membership.mjs",
  ".github/workflows/staging-auth-tenant-negative.yml",
  ".github/workflows/staging-tenant-b-fixture-cleanup.yml",
  ".github/workflows/staging-p0-http.yml",
  "tests/staging/run-p0-with-login.mjs",
];

async function walk(dir) {
  const out = [];
  for (const entry of await readdir(path.join(root, dir), { withFileTypes: true })) {
    const p = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...await walk(p));
    else if (/\.(mjs|js|ts|yml|yaml)$/.test(entry.name)) out.push(p);
  }
  return out;
}

test("legacy fixture creation and password-based tenant workflows are absent; OIDC workflow is explicit", async () => {
  for (const p of retiredPaths) await assert.rejects(access(path.join(root, p)));
  const activeFiles = (await Promise.all(activeRoots.map(walk))).flat();
  const forbidden = /STAGING_TENANT_[AB]_(?:USERNAME|PASSWORD)|STAGING_TEST_(?:USERNAME|PASSWORD)|staging-auth-tenant-negative|staging-tenant-b-fixture-cleanup|staging-p0-http|run-p0-with-login/i;
  const hits = [];
  for (const p of activeFiles) {
    const source = await readFile(path.join(root, p), "utf8");
    if (forbidden.test(source)) hits.push(p);
  }
  assert.deepEqual(hits, []);
  const workflow = await readFile(path.join(root, ".github/workflows/staging-tenant-isolation-acceptance.yml"), "utf8");
  const probe = await readFile(path.join(root, "tests/runtime/dlice-tenant-jwt-isolation.mjs"), "utf8");
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /id-token: write/);
  assert.match(workflow, /staging-tenant-session/);
  assert.doesNotMatch(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY|USERNAME|PASSWORD|grant_type=password/);
  assert.match(probe, /STAGING_TENANT_A_ACCESS_TOKEN/);
  assert.match(probe, /STAGING_TENANT_B_ACCESS_TOKEN/);
});

test("IT identity remains Auth-only and no fixture repair is part of tenant isolation probes", async () => {
  const provisioner = await readFile(path.join(root, "tests/staging/provision-it-auth-only.mjs"), "utf8");
  const probe = await readFile(path.join(root, "tests/runtime/dlice-tenant-jwt-isolation.mjs"), "utf8");
  assert.match(provisioner, /memberships\.length, 0/);
  assert.match(provisioner, /assignments\.length, 0/);
  assert.match(provisioner, /profiles\.length, 0/);
  assert.match(probe, /resolveTenantFixtures/);
  assert.match(probe, /tenantIdsDistinct/);
  assert.doesNotMatch(probe, /STAGING_SUPABASE_SERVICE_ROLE_KEY|createUser|insert\(|update\(|delete\(/i);
});
