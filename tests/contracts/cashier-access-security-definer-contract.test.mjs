import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  "supabase/migrations/20261221140100_cashier_access_security_definer_least_privilege.sql",
  "utf8",
);
const source = readFileSync(
  "supabase/migrations/20261220172051_audit_idempotent_cashier_access_verification.sql",
  "utf8",
);

test("Cashier attestation is a narrow SECURITY DEFINER RPC with pinned search_path", () => {
  assert.match(migration, /ALTER FUNCTION public\.dlice_set_tenant_cashier_access_atomic\(uuid, uuid, uuid\)[\s\S]*SECURITY DEFINER[\s\S]*SET search_path = ''/i);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.dlice_set_tenant_cashier_access_atomic\(uuid, uuid, uuid\)[\s\S]*FROM PUBLIC, anon, authenticated/i);
  assert.match(migration, /GRANT EXECUTE ON FUNCTION public\.dlice_set_tenant_cashier_access_atomic\(uuid, uuid, uuid\)[\s\S]*TO service_role/i);
  assert.doesNotMatch(migration, /GRANT\s+SELECT\s+ON\s+auth\.users/i);
});

test("Cashier attestation retains server-role and Platform Owner authorization checks", () => {
  assert.match(source, /auth\.jwt\(\)->>'role'[\s\S]*service_role/);
  assert.match(source, /v_actor_role<>'owner'[\s\S]*v_actor_platform_owner is distinct from 'true'::jsonb/);
  assert.match(source, /v_target_confirmed_at is null/);
  assert.match(source, /v_assignment_count<>1[\s\S]*v_assignment_branch_id is distinct from p_branch_id/);
});
