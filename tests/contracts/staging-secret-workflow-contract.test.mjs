import test from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
const workflow=readFileSync(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const probe=readFileSync("tests/runtime/dlice-tenant-jwt-isolation.mjs","utf8");
const edge=readFileSync("supabase/functions/dlice-orders/index.ts","utf8");
const start=workflow.indexOf("  tenant-isolation:");
const end=workflow.indexOf("  migration-reconciliation:",start);
const tenant=workflow.slice(start,end);
test("single master workflow replaces legacy tenant acceptance workflow files",()=>{
 const files=readdirSync(".github/workflows").filter(name=>/\.ya?ml$/i.test(name));
 assert.deepEqual(files,["dlice-master-staging-acceptance.yml"]);
 assert.match(workflow,/workflow_dispatch:/);
 assert.ok(start>=0&&end>start);
});
test("role-based P01-P15 requires six unique identities and Auth-only IT",()=>{
 assert.match(tenant,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(tenant,/github\.event_name == 'workflow_dispatch'/);
 assert.match(tenant,/environment:\s*staging/);
 for(const id of ["STAGING_OWNER_USER_ID","STAGING_RESELLER_USER_ID","STAGING_BRANCH_MANAGER_USER_ID","STAGING_CASHIER_USER_ID","STAGING_FINANCE_USER_ID","STAGING_IT_USER_ID"])assert.ok(tenant.includes(id));
 assert.match(probe,/new Set\(Object\.values\(ids\)\)\.size!==6/);
 assert.match(probe,/STAGING_IT_must_have_no_operational_profile/);
 assert.match(probe,/STAGING_IT_must_have_zero_memberships_and_branch_assignments/);
 assert.match(probe,/const specs=\[\["P01"[\s\S]*?"P15"/);
 assert.match(edge,/const TENANT_ISOLATION_RELEASED = false;/);
 assert.match(edge,/const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});
test("P01-P15 is read-only and never repairs role fixtures",()=>{
 assert.match(probe,/No fixture repair, membership grant, branch assignment, or business-row mutation/);
 assert.doesNotMatch(probe,/insert\(|update\(|delete\(/i);
 assert.match(probe,/revokeLocalSession/);
 assert.doesNotMatch(tenant,/STAGING_TENANT_[AB]_(USERNAME|PASSWORD)/);
});
