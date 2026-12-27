import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const draft = await readFile(
  new URL("../../docs/implementation/sql/pos-tenant-account-resolver-boolean-claim-review-draft.sql", import.meta.url),
  "utf8",
);
const edge = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);

test("tenant resolver accepts only a JSON boolean true Platform Owner claim", () => {
  assert.match(draft, /jsonb_typeof\(auth\.jwt\(\) -> 'app_metadata' -> 'platform_owner'\) = 'boolean'/);
  assert.match(draft, /\(auth\.jwt\(\) -> 'app_metadata' -> 'platform_owner'\) = 'true'::jsonb/);
  assert.match(draft, /COALESCE\([\s\S]*?false\s*\)/);
  assert.doesNotMatch(draft, /app_metadata'\s*->>\s*'platform_owner'/);
});

test("tenant resolver still requires active membership for non-Platform-Owner callers", () => {
  assert.match(draft, /IF NOT v_platform_owner AND NOT EXISTS/);
  assert.match(draft, /tm\.tenant_id = p_tenant_id/);
  assert.match(draft, /tm\.user_id = v_user_id/);
  assert.match(draft, /tm\.status = 'active'/);
  assert.match(draft, /POS_TENANT_MEMBERSHIP_REQUIRED/);
  assert.match(draft, /SET search_path TO ''/);
  assert.match(draft, /REVOKE ALL[\s\S]*FROM PUBLIC, anon, service_role/);
  assert.match(draft, /GRANT EXECUTE[\s\S]*TO authenticated/);
});

test("security correction remains a review draft and cannot open tenant release gates", () => {
  assert.match(draft, /REVIEW DRAFT ONLY/);
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge, /const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});
