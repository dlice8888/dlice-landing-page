import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const procurement=await readFile("tests/staging/procurement-receiving-positive.mjs","utf8");
const authHelper=await readFile("tests/runtime/staging-passwordless-auth.mjs","utf8");
function block(id,next){const start=workflow.indexOf("  "+id+":");assert.ok(start>=0,"missing "+id);const end=next?workflow.indexOf("  "+next+":",start+1):workflow.length;assert.ok(end>start);return workflow.slice(start,end);}
const tenant=block("tenant-isolation","migration-reconciliation");
const procurementJob=block("procurement-positive-e2e","cashier-access-verification");
const e6=block("authenticated-e6","acceptance-summary");
test("positive Staging operations remain manually gated in the master workflow",()=>{
 assert.match(procurementJob,/github\.event_name == 'workflow_dispatch'/);
 assert.match(procurementJob,/inputs\.confirm_staging_procurement_mutations == true/);
 assert.match(procurementJob,/environment:\s*staging/);
 assert.match(procurementJob,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
 assert.doesNotMatch(procurementJob,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);
 assert.match(e6,/inputs\.confirm_staging_mutations == true/);
 assert.match(e6,/github\.event_name == 'workflow_dispatch'/);
 assert.match(e6,/environment:\s*staging/);
});
test("positive procurement E2E uses existing Auth identities via one-time magic links",()=>{
 assert.match(procurement,/tokenForExistingUser/);
 assert.match(procurement,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
 assert.doesNotMatch(procurement,/grant_type=password/);
 assert.match(procurement,/STAGING_BRANCH_MANAGER_USER_ID/);
 assert.match(procurement,/STAGING_FINANCE_USER_ID/);
});
test("passwordless helper never creates or mutates Auth users",()=>{
 assert.ok(authHelper.includes("auth/v1/admin/generate_link"));
 assert.ok(authHelper.includes("auth/v1/verify"));
 assert.ok(authHelper.includes("auth/v1/logout?scope=local"));
 assert.doesNotMatch(authHelper,/createUser|updateUserById|password:/);
});
test("P01-P15 tenant probes are separate from positive-path mutation jobs",()=>{
 assert.match(tenant,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(tenant,/github\.event_name == 'workflow_dispatch'/);
 assert.match(tenant,/environment:\s*staging/);
 assert.match(tenant,/Run read-only role-based P01-P15/);
 assert.doesNotMatch(tenant,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);
});
