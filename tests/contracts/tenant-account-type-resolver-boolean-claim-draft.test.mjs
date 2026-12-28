import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(
  new URL("../../supabase/migrations/20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql", import.meta.url),
  "utf8",
);
const edge = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);

test("POS tenant resolver accepts only a JSON boolean true Platform Owner claim", () => {
  assert.match(migration, /jsonb_typeof\(auth\.jwt\(\) -> 'app_metadata' -> 'platform_owner'\) = 'boolean'/);
  assert.match(migration, /\(auth\.jwt\(\) -> 'app_metadata' -> 'platform_owner'\) = 'true'::jsonb/);
  assert.doesNotMatch(migration, /auth\.jwt\(\)\s*->\s*'app_metadata'\s*->>\s*'platform_owner'/);
});

test("POS tenant resolver retains active membership checks for non-Platform-Owner callers", () => {
  assert.match(migration, /IF NOT v_platform_owner AND NOT EXISTS/);
  assert.match(migration, /tm\.tenant_id = p_tenant_id/);
  assert.match(migration, /tm\.user_id = v_user_id/);
  assert.match(migration, /tm\.status = 'active'/);
  assert.match(migration, /POS_TENANT_MEMBERSHIP_REQUIRED/);
  assert.match(migration, /SET search_path TO ''/);
  assert.match(migration, /REVOKE ALL[\s\S]*FROM PUBLIC, anon, service_role/);
  assert.match(migration, /GRANT EXECUTE[\s\S]*TO authenticated/);
});

test("Platform Owner JSON-boolean correction does not open tenant release gates", () => {
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge, /const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});
