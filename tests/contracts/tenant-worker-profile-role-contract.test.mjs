import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile("supabase/functions/dlice-orders/index.ts", "utf8");
const permissions = await readFile("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");
const erp = await readFile("erp.html", "utf8");
const migration = await readFile("supabase/migrations/20261119155309_add_branch_worker_profile_role.sql", "utf8");
const workflow = await readFile(".github/workflows/quality-checks.yml", "utf8");
const assignmentMigration = await readFile("supabase/migrations/20261124121124_atomic_branch_assignment_audit.sql", "utf8");

test("branch_worker is a non-owner identity classification, not a permission grant", () => {
  assert.match(migration, /'sales_admin'::text,\s*'branch_worker'::text,\s*'owner'::text/);
  assert.match(edge, /isPlatformOwnerIdentity\(\{/);
  assert.match(edge, /profileRole:\s*profile\.role/);
  assert.match(edge, /profileIsActive:\s*profile\.is_active/);
  assert.match(edge, /appMetadata:\s*userData\.user\.app_metadata/);
  assert.match(edge, /allowlistedUserIds:\s*PLATFORM_OWNER_USER_IDS/);
  assert.match(permissions, /profileRole\s*===\s*"owner"/);
  assert.match(permissions, /allowlisted\s*&&/);
  assert.match(permissions, /appMetadata\?\.platform_owner\s*===\s*true/);
  assert.match(edge, /resolveTenantScopedPermissions\(memberships\)/);
  assert.match(edge, /Never authorize tenant actions from global admin_profiles\.permissions/);
});

test("only a verified platform Owner can change a non-owner profile classification", () => {
  const start = edge.indexOf('if (action === "admin-set-profile-role")');
  const end = edge.indexOf('if (action === "admin-set-active")', start);
  assert.ok(start >= 0 && end > start, "profile-role handler must exist");
  const handler = edge.slice(start, end);
  assert.match(handler, /if\s*\(!isPlatformOwner\)/);
  assert.match(handler, /\["sales_admin", "branch_worker"\]/);
  assert.match(handler, /target\.role === "owner"/);
  assert.match(handler, /tenant_memberships/);
  assert.match(handler, /tenant_owner.*tenant_admin/);
  assert.match(handler, /branch_assignments/);
  assert.match(handler, /employment_status", "active"/);
  assert.match(handler, /tenantIds\.has\(assignment\.branches\?\.tenant_id\)/);
  assert.match(handler, /dlice_update_admin_profile_role_audited/);
  assert.doesNotMatch(handler, /from\("admin_profiles"\)\.update/);
  assert.doesNotMatch(handler, /from\("admin_audit_logs"\)\.insert/);
});

test("branch_worker UI uses the Owner-only role action and does not grant global permissions", () => {
  assert.match(erp, /id="staffRolePanel"/);
  assert.match(erp, /value="branch_worker"/);
  assert.match(erp, /admin-set-profile-role/);
  assert.match(erp, /Branch Worker bukan Owner\/Admin/);
});

test("Reseller order navigation fails closed without the tenant orders permission", () => {
  assert.match(erp, /function allowedNav\(item\)\{if\(item\[0\]==='resellerOrders'\)return has\('orders'\)/);
  assert.match(erp, /function has\(p\)\{return isOwner\(\)\|\|\(profile\?\.permissions\|\|\[\]\)\.includes\(p\)/);
  assert.match(erp, /if\(!navItems\.some\(x=>x\[0\]===view&&allowedNav\(x\)\)\)view='dashboard'/);
});

test("Platform & Tenant navigation is reachable only by the verified platform Owner", () => {
  assert.match(erp, /\['platform','Platform & Tenant','branches'\]/);
  assert.match(erp, /if\(item\[0\]==='platform'\)return isOwner\(\)/);
  assert.doesNotMatch(erp, /if\(item\[0\]==='platform'\)return isOwner\(\)\|\|has\('branches'\)/);
  assert.match(erp, /if\(activeView==='platform'\)\{await loadTenants\(\);await loadIntegrations\(\);await loadBackupRuns\(\)/);
});

test("Platform Owner tenant, integration and backup views are global while tenant users remain scoped", () => {
  const tenantStart = edge.indexOf('if (action === "erp-list-tenants")');
  const tenantEnd = edge.indexOf('if (action === "erp-list-backup-restore-runs")', tenantStart);
  assert.ok(tenantStart >= 0 && tenantEnd > tenantStart);
  const tenantHandler = edge.slice(tenantStart, tenantEnd);
  assert.match(tenantHandler, /if\(!isOwner&&!tenantIds\.length\)/);
  assert.match(tenantHandler, /if\(!isOwner\)q=q\.in\("id",tenantIds\)/);
  assert.doesNotMatch(tenantHandler, /if\(!tenantIds\.length\)return fail/);

  const backupStart = tenantEnd;
  const backupEnd = edge.indexOf('if (action === "erp-list-tenant-memberships")', backupStart);
  assert.ok(backupEnd > backupStart);
  const backupHandler = edge.slice(backupStart, backupEnd);
  assert.match(backupHandler, /if\(!isOwner&&!tenantIds\.length\)/);
  assert.match(backupHandler, /if\(!isOwner\)q=q\.in\("tenant_id",tenantIds\)/);
  assert.doesNotMatch(backupHandler, /if\(tenantIds\.length\)q=q\.in/);

  const integrationStart = edge.indexOf('if (action === "erp-list-integrations")');
  const integrationEnd = edge.indexOf('if (action === "erp-save-integration")', integrationStart);
  assert.ok(integrationStart >= 0 && integrationEnd > integrationStart);
  const integrationHandler = edge.slice(integrationStart, integrationEnd);
  assert.match(integrationHandler, /if\(!isOwner&&!tenantIds\.length\)/);
  assert.match(integrationHandler, /if\(!isOwner\)q=q\.in\("tenant_id",tenantIds\)/);
  assert.doesNotMatch(integrationHandler, /if\(!tenantIds\.length\)return fail/);
});

test("integration connection secrets and raw config are never returned to the browser", () => {
  const listStart = edge.indexOf('if (action === "erp-list-integrations")');
  const listEnd = edge.indexOf('if (action === "erp-save-integration")', listStart);
  assert.ok(listStart >= 0 && listEnd > listStart);
  const listHandler = edge.slice(listStart, listEnd);
  assert.doesNotMatch(listHandler, /select\([^\n]*config|select\("[^"]*secret_reference/);
  assert.match(listHandler, /has_config:true/);

  const saveEnd = edge.indexOf('if (action === "erp-create-backup-restore-run")');
  const saveStart = listEnd;
  assert.ok(saveEnd > saveStart);
  const saveHandler = edge.slice(saveStart, saveEnd);
  assert.match(saveHandler, /select\("id,tenant_id,provider,display_name,status,updated_at"\)/);
  assert.match(saveHandler, /connection:\{\.\.\.connection,has_config:true\}/);
  assert.doesNotMatch(saveHandler, /select\("[^"]*(?:config|secret_reference)/);

  const loadStart = erp.indexOf("async function loadIntegrations()");
  const loadEnd = erp.indexOf("\n", loadStart);
  const loadUi = erp.slice(loadStart, loadEnd > loadStart ? loadEnd : loadStart + 1200);
  assert.match(loadUi, /Konfigurasi tersimpan; detail sensitif hanya diproses server/);
  assert.doesNotMatch(loadUi, /JSON\.stringify\(x\.config/);
  assert.doesNotMatch(loadUi, /x\.secret_reference/);
});

test("quality workflow executes this contract test", () => {
  assert.match(workflow, /node --test tests\/contracts\/tenant-worker-profile-role-contract\.test\.mjs/);
});

test("branch assignment uses a service-role-only atomic audited RPC", () => {
  const start = edge.indexOf('if (action === "erp-save-assignment")');
  const end = edge.indexOf('if (action === "erp-list-inventory")', start);
  assert.ok(start >= 0 && end > start, "branch assignment handler must exist");
  const handler = edge.slice(start, end);
  assert.match(handler, /if\s*\(!isOwner\)/);
  assert.match(handler, /admin\.rpc\("dlice_save_branch_assignment_audited"/);
  assert.match(handler, /p_actor_user_id:\s*actor\.user\.id/);
  assert.match(handler, /Penugasan dan audit tidak dapat disimpan secara atomik/);
  assert.doesNotMatch(handler, /from\("branch_assignments"\)\.upsert/);
  assert.doesNotMatch(handler, /from\("admin_audit_logs"\)\.insert/);
  assert.match(assignmentMigration, /\(auth\.jwt\(\)\s*->>\s*'role'\)\s+is distinct from 'service_role'/i);
  assert.doesNotMatch(assignmentMigration, /auth\.role\(\)/i);
  assert.match(assignmentMigration, /revoke all on function public\.dlice_save_branch_assignment_audited/i);
  assert.match(assignmentMigration, /grant execute on function public\.dlice_save_branch_assignment_audited/i);
  assert.match(assignmentMigration, /insert into public\.admin_audit_logs/i);
});
