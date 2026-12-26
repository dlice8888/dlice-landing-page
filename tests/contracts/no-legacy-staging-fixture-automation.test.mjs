import assert from "node:assert/strict";
import { access, readFile, readdir } from "node:fs/promises";
import test from "node:test";
import path from "node:path";

const root = process.cwd();
const activeRoots = ["tests/staging", "tests/runtime", ".github/workflows", "scripts/qa"];
const retiredPaths = [
  "tests/staging/bootstrap-qa-accounts.mjs",
  "tests/staging/tenant-isolation-existing-identity.mjs",
  "tests/runtime/tenant-fixture-discovery.mjs",
  "scripts/qa/cleanup-tenant-b-extra-membership.mjs",
  ".github/workflows/staging-auth-tenant-negative.yml",
  ".github/workflows/staging-tenant-b-fixture-cleanup.yml",
  ".github/workflows/staging-p0-http.yml",
  "tests/staging/run-p0-with-login.mjs",
];

async function walk(dir) {
  const out=[];
  for (const entry of await readdir(path.join(root,dir),{withFileTypes:true})) {
    const p=path.join(dir,entry.name);
    if(entry.isDirectory()) out.push(...await walk(p));
    else if(/\.(mjs|js|ts|yml|yaml)$/.test(entry.name)) out.push(p);
  }
  return out;
}

test("legacy Tenant A/B fixture scripts and workflows are not executable from active paths", async () => {
  for (const p of retiredPaths) await assert.rejects(access(path.join(root,p)));
  const activeFiles=(await Promise.all(activeRoots.map(walk))).flat();
  const forbidden=/STAGING_TENANT_[AB]|STAGING_TEST_BRANCH_[AB]|QA-TENANT-B|QA-DLICE-[AB]\b|Tenant [AB]\b/;
  const hits=[];
  for(const p of activeFiles) {
    const source=await readFile(path.join(root,p),"utf8");
    if(forbidden.test(source)) hits.push(p);
  }
  assert.deepEqual(hits,[]);
});

test("current identity provisioning is role-based and IT has no tenant/branch scope requirement", async () => {
  const workflow=await readFile(path.join(root,".github/workflows/dlice-master-staging-acceptance.yml"),"utf8");
  const provisioner=await readFile(path.join(root,"tests/staging/provision-it-auth-only.mjs"),"utf8");
  const probe=await readFile(path.join(root,"tests/runtime/dlice-tenant-jwt-isolation.mjs"),"utf8");
  assert.match(workflow,/STAGING_IT/);
  assert.match(provisioner,/memberships\.length, 0/);
  assert.match(provisioner,/assignments\.length, 0/);
  assert.match(provisioner,/profiles\.length, 0/);
  assert.match(probe,/STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(probe,/STAGING_IT_USER_ID/);
  assert.doesNotMatch(probe,/STAGING_TENANT_[AB]|QA-TENANT-B|QA-DLICE-[AB]\b/);
});
