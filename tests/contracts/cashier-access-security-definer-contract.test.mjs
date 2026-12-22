import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  "supabase/migrations/20261221142819_cashier_access_invoker_auth_admin_confirmation.sql",
  "utf8",
);
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const original = readFileSync(
  "supabase/migrations/20261220172051_audit_idempotent_cashier_access_verification.sql",
  "utf8",
);

test("Cashier attestation remains SECURITY INVOKER and never reads auth.users", () => {
  assert.match(migration, /security invoker[\s\S]*set search_path=''|set search_path=''[\s\S]*security invoker/i);
  const executableSql = migration.replace(/^\s*--.*$/gm, "");
  assert.doesNotMatch(executableSql, /security definer|auth\.users/i);
  assert.match(migration, /revoke all on function public\.dlice_set_tenant_cashier_access_atomic[\s\S]*from public, anon, authenticated/i);
  assert.match(migration, /grant execute on function public\.dlice_set_tenant_cashier_access_atomic[\s\S]*to service_role/i);
});

test("Edge Function verifies Platform Owner and target confirmation through Auth Admin", () => {
  assert.ok(edge.includes("const isPlatformOwner = isPlatformOwnerIdentity({ userId: actor.user.id, profileRole: actor.profile.role, profileIsActive: actor.profile.is_active, appMetadata: actor.user.app_metadata, allowlistedUserIds: PLATFORM_OWNER_USER_IDS });"));
  assert.match(edge, /const isOwner = isPlatformOwner/);
  assert.ok(edge.includes('if(!isOwner)return fail("Hanya Platform Owner yang dapat menetapkan membership Cashier/POS.",403,origin);'));
  assert.match(edge, /admin\.auth\.admin\.getUserById\(userId\)/);
  assert.match(edge, /email_confirmed_at\|\|targetAuthUser\.phone_confirmed_at/);
  assert.match(edge, /admin\.rpc\("dlice_set_tenant_cashier_access_atomic"/);
});

test("Cashier attestation preserves service-role, active Owner, membership, branch and job checks", () => {
  assert.match(original, /auth\.jwt\(\)->>'role'[\s\S]*service_role/);
  assert.match(original, /v_actor_role<>'owner'[\s\S]*v_actor_active is not true/);
  assert.match(original, /v_membership_status<>'active'/);
  assert.match(original, /v_assignment_count<>1[\s\S]*v_assignment_branch_id is distinct from p_branch_id/);
  assert.match(original, /v_job_code<>'cashier'[\s\S]*v_job_permissions is distinct from '\["pos"\]'::jsonb/);
  const executableSql = migration.replace(/^\s*--.*$/gm, "");
  assert.doesNotMatch(executableSql, /auth\.users/);
});
