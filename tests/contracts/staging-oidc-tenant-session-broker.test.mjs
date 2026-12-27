import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const broker = readFileSync("supabase/functions/staging-tenant-session/index.ts", "utf8");
const claims = readFileSync("supabase/functions/staging-tenant-session/claims.ts", "utf8");
const migration = readFileSync("docs/migration-source-archive/2026-12-27/20261216005000_staging_machine_session_issuance_audit.sql", "utf8");
const config = readFileSync("supabase/config.toml", "utf8");
const docs = readFileSync("docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md", "utf8");

test("broker verifies signed GitHub OIDC claims before issuing an existing-user session", () => {
  assert.match(broker, /createRemoteJWKSet/);
  assert.match(broker, /jwtVerify/);
  assert.match(broker, /isTrustedStagingWorkflowClaims/);
  assert.match(claims, /dlice-master-staging-acceptance\.yml@refs\/heads\/staging/);
  assert.match(claims, /repository_id/);
  assert.match(claims, /repository_owner_id/);
  assert.match(claims, /event_name/);
  assert.match(claims, /workflow_dispatch/);
  assert.match(broker, /claims\.run_id/);
  assert.match(broker, /claims\.run_attempt/);
  assert.match(broker, /claims\.jti/);
  assert.match(broker, /from\("tenant_memberships"\)/);
  assert.match(broker, /activeTenantIds\.size !== 1/);
  assert.match(broker, /membership\.role !== "branch_manager"/);
  assert.match(broker, /select\("is_active,role"\)/);
  assert.match(broker, /profile\?\.role !== "sales_admin"/);
  assert.match(broker, /generateLink/);
  assert.match(broker, /verifyOtp/);
  assert.match(broker, /expiresAt - nowSeconds > 3600/);
  assert.match(broker, /session_lifetime_out_of_policy/);
  assert.doesNotMatch(broker, /auth\.admin\.createUser|\.from\(["'](?:tenants|tenant_memberships|branch_assignments)["']\)\.(?:insert|upsert)/);
  assert.match(broker, /origin_not_allowed/);
  assert.match(broker, /cache-control.*no-store/);
});

test("issuance audit migration is preserved but not active until protected rollout approval", () => {
  assert.equal(existsSync("supabase/migrations/20261216005000_staging_machine_session_issuance_audit.sql"), false);
  assert.match(migration, /create table if not exists public\.staging_machine_session_issuances/i);
  assert.match(migration, /unique \(github_run_id, github_run_attempt, tenant_slot\)/i);
  assert.match(migration, /unique \(github_jti, tenant_slot\)/i);
  assert.match(migration, /enable row level security/i);
  assert.match(migration, /revoke all .* from public, anon, authenticated/i);
  assert.match(migration, /grant all .* to service_role/i);
  assert.match(migration, /auth_user_id uuid not null references auth\.users/i);
});

test("local Supabase function verification is disabled only because the endpoint verifies GitHub OIDC itself", () => {
  assert.match(config, /\[functions\.staging-tenant-session\][\s\S]*verify_jwt = false/);
  assert.match(broker, /jwtVerify/);
  assert.match(docs, /does not bypass Supabase Auth/);
});

test("documentation does not claim that the current master workflow already invokes the broker", () => {
  assert.match(docs, /not yet wired into the master workflow/);
  assert.match(docs, /must remain pending until/);
});
