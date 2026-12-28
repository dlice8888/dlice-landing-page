import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const procurement=await readFile("tests/staging/procurement-receiving-positive.mjs","utf8");
const isolation=await readFile("tests/runtime/dlice-tenant-jwt-isolation.mjs","utf8");
const policy=await readFile("scripts/staging/mutation-policy-audit.mjs","utf8");
function block(id,next){const start=workflow.indexOf("  "+id+":");assert.ok(start>=0);const end=next?workflow.indexOf("  "+next+":",start+1):workflow.length;assert.ok(end>start);return workflow.slice(start,end);}
const tenant=block("tenant-isolation","migration-reconciliation");
const procurementJob=block("procurement-positive-e2e","owner-import");
test("P01-P15 is manual-only on trusted Staging with both release gates closed",()=>{
 assert.match(tenant,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(tenant,/github\.event_name == 'workflow_dispatch'/);
 assert.match(tenant,/environment:\s*staging/);
 assert.match(tenant,/tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
 assert.doesNotMatch(tenant,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);
 assert.match(isolation,/STAGING_IT_must_have_no_operational_profile/);
 assert.match(isolation,/STAGING_IT_must_have_zero_memberships_and_branch_assignments/);
 assert.match(workflow,/TENANT_ISOLATION_RELEASED = false/);
 assert.match(workflow,/PUBLIC_TENANT_ROUTING_RELEASED = false/);
});
test("positive procurement writes require their own explicit confirmation",()=>{
 assert.match(procurementJob,/github\.event_name == 'workflow_dispatch'/);
 assert.match(procurementJob,/inputs\.confirm_staging_procurement_mutations == true/);
 assert.match(procurementJob,/environment:\s*staging/);
 assert.match(procurement,/resolveAssignedProcurementFixture/);
 assert.match(procurement,/STAGING_BRANCH_MANAGER_USER_ID/);
 assert.match(procurement,/STAGING_FINANCE_USER_ID/);
});
test("policy audit keeps read-only probes and positive mutation jobs separate",()=>{
 assert.match(policy,/P01-P15 must remain manual-only on trusted Staging/);
 assert.match(policy,/hosted migration apply must be manual Staging-only, separately confirmed, exact-set gated, and preflight dependent/);
 assert.match(policy,/migration apply is explicit and Staging-only/);
 assert.match(policy,/supabase db push --include-all --dry-run --remote/);
 assert.match(policy,/supabase db push --include-all --yes --remote/);
 assert.match(policy,/all positive-path and identity mutation jobs are manual Staging-only with dedicated confirmations/);
 assert.match(policy,/MASTER MUTATION POLICY PASS/);
});
