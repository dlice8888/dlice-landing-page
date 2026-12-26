import assert from "node:assert/strict";
import { access, readFile, readdir } from "node:fs/promises";
import test from "node:test";
import path from "node:path";
const root=process.cwd();
const activeRoots=["tests/staging","tests/runtime",".github/workflows","scripts/qa"];
const retiredPaths=[
 "tests/staging/bootstrap-qa-accounts.mjs",
 "tests/staging/tenant-isolation-existing-identity.mjs",
 "scripts/qa/cleanup-tenant-b-extra-membership.mjs",
 ".github/workflows/staging-auth-tenant-negative.yml",
 ".github/workflows/staging-tenant-b-fixture-cleanup.yml",
 ".github/workflows/staging-p0-http.yml",
 ".github/workflows/disposable-migration-replay.yml",
 ".github/workflows/pos-checkout.yml",
 ".github/workflows/procurement-supplier.yml",
 ".github/workflows/reseller-sales-pricing.yml",
 ".github/workflows/staging-runtime-cors-probes.yml",
 ".github/workflows/quality-checks.yml",
 ".github/workflows/staging-provision-it-identity.yml"
];
async function walk(dir){const out=[];for(const entry of await readdir(path.join(root,dir),{withFileTypes:true})){const p=path.join(dir,entry.name);if(entry.isDirectory())out.push(...await walk(p));else if(/\.(mjs|js|ts|yml|yaml)$/.test(entry.name))out.push(p);}return out;}
test("legacy Tenant A/B fixture automation and child workflows are absent",async()=>{
 for(const p of retiredPaths)await assert.rejects(access(path.join(root,p)));
 const active=(await Promise.all(activeRoots.map(walk))).flat().filter(p=>p!=="tests/runtime/tenant-fixture-discovery.mjs");
 const forbidden=/STAGING_TENANT_[AB]|STAGING_TEST_BRANCH_[AB]|QA-TENANT-B|QA-DLICE-[AB]\b|Tenant [AB]\b/;
 const hits=[];for(const p of active){const source=await readFile(path.join(root,p),"utf8");if(forbidden.test(source))hits.push(p);}
 assert.deepEqual(hits,[]);
});
test("current IT identity provisioning is manual Staging-only and remains Auth-only",async()=>{
 const workflow=await readFile(path.join(root,".github/workflows/dlice-master-staging-acceptance.yml"),"utf8");
 const provisioner=await readFile(path.join(root,"tests/staging/provision-it-auth-only.mjs"),"utf8");
 const probe=await readFile(path.join(root,"tests/runtime/dlice-tenant-jwt-isolation.mjs"),"utf8");
 const s=workflow.indexOf("  staging-it-identity-provisioning:");
 const e=workflow.indexOf("  owner-auth-repair:",s+1);
 assert.ok(s>=0&&e>s);const job=workflow.slice(s,e);
 assert.match(job,/github\.event_name == 'workflow_dispatch'/);
 assert.match(job,/inputs\.confirm_create_it_identity == true/);
 assert.match(job,/environment:\s*staging/);
 assert.match(job,/tests\/staging\/provision-it-auth-only\.mjs/);
 assert.match(provisioner,/memberships\.length, 0/);
 assert.match(provisioner,/assignments\.length, 0/);
 assert.match(provisioner,/profiles\.length, 0/);
 assert.match(probe,/STAGING_IT_USER_ID/);
 assert.match(probe,/STAGING_IT_must_have_zero_memberships_and_branch_assignments/);
});
