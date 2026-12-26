import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const runner=await readFile("tests/staging/procurement-receiving-positive.mjs","utf8");
const s=workflow.indexOf("  procurement-positive-e2e:");
const e=workflow.indexOf("  authenticated-reseller-e6:",s+1);
assert.ok(s>=0&&e>s);
const job=workflow.slice(s,e);
test("procurement P2P positive E2E is separate, explicit and Staging-only",()=>{
 assert.match(job,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(job,/github\.event_name == 'workflow_dispatch'/);
 assert.match(job,/inputs\.confirm_staging_procurement_mutations == true/);
 assert.match(job,/environment:\s*staging/);
 assert.match(job,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
 assert.doesNotMatch(job,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);
});
test("procurement E2E uses existing role identities and guarded receiving workflow",()=>{
 assert.match(runner,/tokenForExistingUser|resolveAssignedProcurementFixture/);
 assert.match(runner,/STAGING_BRANCH_MANAGER_USER_ID/);
 assert.match(runner,/STAGING_FINANCE_USER_ID/);
 assert.doesNotMatch(runner,/grant_type=password/);
});
