import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile("supabase/functions/dlice-orders/index.ts", "utf8");
const helper = await readFile("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");

test("global tenant release cannot unlock uncertified admin or ERP actions", () => {
  assert.match(edge, /shouldBlockTenantSensitiveAction\\(action,\\s*isPlatformOwner\\)/);
  assert.doesNotMatch(edge, /!TENANT_ISOLATION_RELEASED[\\s\\S]{0,400}isTenantSensitiveAction/);
  assert.doesNotMatch(edge, /TENANT_SCOPE_UNCERTIFIED_ACTIONS/);
  assert.match(helper, /return !isPlatformOwner && isTenantSensitiveAction\\(action\\)/);
});

test("tenant release flags remain fail-closed in this implementation batch", () => {
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge, /const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});
