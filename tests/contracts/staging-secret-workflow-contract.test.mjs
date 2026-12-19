import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/staging-tenant-isolation-acceptance.yml", "utf8");
const probe = readFileSync("tests/runtime/dlice-tenant-jwt-isolation.mjs", "utf8");
const broker = readFileSync("supabase/functions/staging-tenant-session/index.ts", "utf8");
const claims = readFileSync("supabase/functions/staging-tenant-session/claims.ts", "utf8");
const migration = readFileSync("supabase/migrations/20261216005000_staging_machine_session_issuance_audit.sql", "utf8");
const config = readFileSync("supabase/config.toml", "utf8");

test("tenant isolation workflow uses GitHub OIDC and no username/password or service-role secrets", () => {
  assert.match(workflow,/workflow_dispatch:/);
  assert.match(workflow,/id-token: write/);
  assert.match(workflow,/ACTIONS_ID_TOKEN_REQUEST_URL/);
  assert.match(workflow,/staging-tenant-session/);
  assert.match(workflow,/STAGING_TENANT_%s_ACCESS_TOKEN=%s/);
  assert.match(workflow,/environment:\s*staging/);
  assert.match(workflow,/if: github\.ref == 'refs\/heads\/staging'/);
  assert.doesNotMatch(workflow,/STAGING_TENANT_[AB]_(USERNAME|PASSWORD)|STAGING_SUPABASE_(SERVICE_ROLE|SECRET)_KEY/);
  assert.equal(existsSync(".github/workflows/staging-auth-tenant-negative.yml"),false);
});
test("broker validates immutable GitHub workflow identity and exact staging trust boundary", () => {
  assert.match(broker,/createRemoteJWKSet/);
  assert.match(broker,/jwtVerify/);
  assert.match(claims,/refs\/heads\/staging/);
  assert.ok(claims.includes("repo:dlice8888/dlice-landing-page:environment:staging"));
  assert.match(broker,/isTrustedStagingWorkflowClaims/);
  for (const field of ["event_name","workflow_dispatch","repository_id","repository_owner_id","workflow_ref","environment","run_id","run_attempt","jti"]) assert.ok(claims.includes(field) || broker.includes(field));
  assert.doesNotMatch(claims,/"push"/);
  assert.match(broker,/staging_machine_session_issuances/);
  assert.match(broker,/activeTenantIds\.size !== 1/);
  assert.match(broker,/membership\.role !== "branch_manager"/);
  assert.match(broker,/profile\?\.role !== "sales_admin"/);
  assert.match(broker,/generateLink/);
  assert.match(broker,/verifyOtp/);
  assert.match(broker,/session_lifetime_out_of_policy/);
  assert.doesNotMatch(broker,/auth\.admin\.createUser|\.from\(["'](?:tenants|tenant_memberships|branch_assignments)["']\)\.(?:insert|upsert)/);
});
test("session issuance audit is private to service role and replay constrained", () => {
  assert.match(migration,/unique \(github_run_id, github_run_attempt, tenant_slot\)/i);
  assert.match(migration,/unique \(github_jti, tenant_slot\)/i);
  assert.match(migration,/enable row level security/i);
  assert.match(migration,/revoke all .* from public, anon, authenticated/i);
  assert.match(migration,/grant all .* to service_role/i);
});
test("tenant probes consume two different broker-issued user sessions, not passwords", () => {
  assert.match(probe,/STAGING_TENANT_A_ACCESS_TOKEN/);
  assert.match(probe,/STAGING_TENANT_B_ACCESS_TOKEN/);
  assert.match(probe,/tokenA !== tokenB/);
  assert.match(probe,/\/auth\/v1\/user/);
  assert.match(probe,/resolveTenantFixtures/);
  assert.doesNotMatch(probe,/STAGING_TENANT_[AB]_(USERNAME|PASSWORD)|STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(config,/\[functions\.staging-tenant-session\][\s\S]*verify_jwt = false/);
});
