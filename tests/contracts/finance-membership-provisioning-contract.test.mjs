import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("Owner-only Finance membership action rejects Owner identities and validates role scope", () => {
  const start = edge.indexOf('if (action === "admin-set-tenant-finance-access")');
  const end = edge.indexOf('if (action === "admin-set-profile-role")', start);
  assert.ok(start >= 0 && end > start);
  const action = edge.slice(start, end);
  assert.match(action, /if \(!isPlatformOwner\)/);
  assert.match(action, /auth\.admin\.getUserById\(userId\)/);
  assert.match(action, /app_metadata\?\.platform_owner === true/);
  assert.match(action, /membership\.status !== "active"/);
  assert.match(action, /membership\.role !== "finance"/);
  assert.match(action, /profile\.role !== "branch_worker"/);
  assert.match(action, /profile\.is_active !== true/);
  assert.match(action, /profile\.permissions\.includes\("finance"\)/);
});

test("Finance Controller assignment is constrained to the active canonical Head Office branch", () => {
  const start = edge.indexOf('if (action === "admin-set-tenant-finance-access")');
  const end = edge.indexOf('if (action === "admin-set-profile-role")', start);
  const action = edge.slice(start, end);
  assert.match(action, /branches!inner\(tenant_id,code,status\)/);
  assert.match(action, /branches\?\.code === "DLC-HQ"/);
  assert.match(action, /branches\?\.status === "active"/);
  assert.match(action, /job_positions\?\.code === "finance_controller"/);
  assert.match(action, /job_positions\?\.is_head_office === true/);
  assert.match(action, /job_positions\?\.is_active === true/);
  assert.match(action, /default_permissions\.includes\("finance"\)/);
  assert.match(action, /assignments \|\| \[\]\)\.length !== 1/);
  assert.match(action, /dlice_set_tenant_member_permissions_audited/);
  assert.match(action, /p_permissions: \["finance"\]/);
  assert.doesNotMatch(action, /admin_profiles.*update|\.from\("admin_profiles"\)\.update/);
});

test("Owner UI exposes an audited Finance membership workflow with server-side validation", () => {
  assert.match(ui, /id="tenantFinanceAccessPanel"/);
  assert.match(ui, /id="financeAccessTenant"/);
  assert.match(ui, /id="financeAccessUser"/);
  assert.match(ui, /id="loadFinanceAccessCandidates"/);
  assert.match(ui, /id="tenantFinanceAccessForm"/);
  assert.match(ui, /admin-set-tenant-finance-access/);
  assert.match(ui, /staff\.filter\(s=>s\.role===\'branch_worker\'&&s\.is_active===true/);
  assert.match(ui, /s\.permissions\.includes\(\'finance\'\)/);
  assert.match(ui, /fillSelect\(\'financeAccessTenant\'/);
  assert.match(ui, /tenant_id:tenantId,user_id:userId/);
  assert.match(ui, /Profil global tidak diubah/);
});
