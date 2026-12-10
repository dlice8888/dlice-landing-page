import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const source = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const start = source.indexOf('if (action === "admin-set-tenant-finance-access") {');
const end = source.indexOf('if (action === "admin-set-profile-role") {', start);
const handler = source.slice(start, end);

test("Finance membership permission mutation is Owner-only and role-scoped", () => {
  assert.match(source, /"admin-set-tenant-finance-access":\s*"staff"/);
  assert.ok(start >= 0 && end > start, "Owner-guarded Finance action handler must exist");
  assert.match(handler, /if \(!isPlatformOwner\)/);
  assert.match(handler, /membership\.role !== "finance"/);
  assert.match(handler, /membership\.status !== "active"/);
  assert.match(handler, /profile\.role !== "branch_worker"/);
  assert.match(handler, /profile\.permissions\.includes\("finance"\)/);
  assert.match(handler, /job_positions\?\.code === "finance_controller"/);
  assert.match(handler, /job_positions\?\.is_head_office === true/);
  assert.match(handler, /assignment\.branches\?\.tenant_id === tenantId/);
  assert.match(handler, /assignments \|\| \[\]\)\.length !== 1/);
  assert.match(handler, /dlice_set_tenant_member_permissions_audited/);
  assert.match(handler, /p_actor_user_id: actor\.user\.id/);
  assert.match(handler, /p_permissions: \["finance"\]/);
});
