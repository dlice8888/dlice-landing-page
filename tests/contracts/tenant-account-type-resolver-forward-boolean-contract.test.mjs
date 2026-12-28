import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  "supabase/migrations/20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql",
  "utf8",
);
const resolver = migration.slice(
  migration.indexOf("CREATE OR REPLACE FUNCTION public.pos_resolve_tenant_account_type"),
);

test("forward migration hardens Platform Owner claim as JSON boolean, not string", () => {
  assert.match(resolver, /SET search_path TO ''/);
  assert.match(resolver, /\(auth\.jwt\(\) -> 'app_metadata' -> 'platform_owner'\) = 'true'::jsonb/);
  assert.doesNotMatch(resolver, /app_metadata'\s*->>\s*'platform_owner'/);
});

test("forward migration preserves authenticated tenant membership and resolver ACL", () => {
  assert.match(resolver, /IF NOT v_platform_owner AND NOT EXISTS/);
  assert.match(resolver, /tm\.tenant_id = p_tenant_id/);
  assert.match(resolver, /tm\.user_id = v_user_id/);
  assert.match(resolver, /tm\.status = 'active'/);
  assert.match(resolver, /REVOKE ALL ON FUNCTION public\.pos_resolve_tenant_account_type\(uuid\)[\s\S]*FROM PUBLIC, anon, service_role/);
  assert.match(resolver, /GRANT EXECUTE ON FUNCTION public\.pos_resolve_tenant_account_type\(uuid\)[\s\S]*TO authenticated/);
});
