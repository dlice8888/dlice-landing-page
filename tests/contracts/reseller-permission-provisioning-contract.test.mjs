import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const runner=await readFile("scripts/qa/provision-reseller-permissions-staging.mjs","utf8");
const start=workflow.indexOf("  provision-reseller-permission-fixture:");
const end=workflow.indexOf("  qa-finance-controller-provisioning:",start);
const job=workflow.slice(start,end);
test("reseller permission fixture provisioning is a separate manual Staging-only job",()=>{
 assert.ok(start>=0&&end>start);
 assert.match(workflow,/confirm_reseller_permission_fixture/);
 assert.match(job,/github\.event_name == 'workflow_dispatch'/);
 assert.match(job,/inputs\.confirm_reseller_permission_fixture == true/);
 assert.match(job,/environment:\s*staging/);
 assert.match(job,/cancel-in-progress:\s*false/);
 assert.match(job,/scripts\/qa\/provision-reseller-permissions-staging\.mjs/);
 assert.match(job,/STAGING_OWNER_USER_ID/);
 assert.match(job,/STAGING_RESELLER_USER_ID/);
});
test("provisioner verifies exact existing identities, tenant, branch and current grants before mutation",()=>{
 for(const value of ["https://higoadrzxnhzbbwhdbmh.supabase.co","staging.reseller","staging-reseller","STAGING-RESELLER-01","account_type","branch_manager","exactly_one_active_membership","exactly_one_active_branch_assignment","reseller_membership_has_unreviewed_permissions_refusing_overwrite"])assert.ok(runner.includes(value),"missing fixture guard "+value);
 assert.match(runner,/priorPermissions\.length === 0[\s\S]*?priorPermissions\[0\] === "orders"/);
});
test("provisioner changes only tenant-scoped membership permissions through audited Owner RPC",()=>{
 assert.match(runner,/dlice_set_tenant_member_permissions_audited/);
 assert.match(runner,/p_actor_user_id:\s*ownerId/);
 assert.match(runner,/p_target_user_id:\s*resellerId/);
 assert.match(runner,/p_permissions:\s*\["orders"\]/);
 assert.match(runner,/ownerAuth\.app_metadata\?\.platform_owner,\s*true/);
 assert.match(runner,/reseller_permission_audit_event_missing/);
 assert.match(runner,/reseller_membership_permission_postcheck_failed/);
 assert.doesNotMatch(runner,/\.from\(["']tenant_memberships["']\)\.(?:update|insert|upsert|delete)/);
});
