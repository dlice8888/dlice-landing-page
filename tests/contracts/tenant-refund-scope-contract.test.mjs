import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const tenantPermissions = readFileSync("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");

test("refund processing denies unscoped refunds to non-HQ finance actors", () => {
  const start = edge.indexOf('if (action === "erp-process-refund")');
  assert.notEqual(start, -1, "refund processing action exists");
  const next = edge.indexOf('\n  if (action === ', start + 1);
  const handler = edge.slice(start, next === -1 ? undefined : next);
  assert.match(handler, /const financeHQ = await hasFinanceHQ\(\)/);
  assert.match(handler, /if\(!old\.branch_id&&!financeHQ\)return fail\([^\n]*403,origin\)/);
  assert.match(handler, /if\(old\.branch_id&&!financeHQ&&!await actorCanAccessBranch\(old\.branch_id\)\)return fail\([^\n]*403,origin\)/);
  assert.match(handler, /\.eq\("id",id\)\.eq\("status","approved"\)/);
});

test("tenant onboarding stays fail-closed until cross-tenant negative tests are accepted", () => {
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false/);
  assert.match(edge, /actor\.user\.app_metadata\?\.platform_owner === true/);
  assert.doesNotMatch(edge, /user_metadata\?\.platform_owner/);
  assert.match(edge, /if \(!TENANT_ISOLATION_RELEASED\) return fail\("Tenant onboarding is paused until cross-tenant isolation tests pass\.", 423, origin\)/);
});

test("uncertified legacy tenant actions fail closed for non-platform owners", () => {
  assert.match(edge, /const PLATFORM_OWNER_USER_IDS = new Set\(/);
  assert.match(edge, /DLICE_PLATFORM_OWNER_USER_IDS/);
  assert.match(edge, /\[0-9a-f\]\{8\}-\[0-9a-f\]\{4\}-\[0-9a-f\]\{4\}-\[0-9a-f\]\{4\}-\[0-9a-f\]\{12\}/i, "platform-owner allowlist accepts only canonical UUID-shaped IDs");
  assert.match(edge, /shouldBlockTenantSensitiveAction\(action,\s*isPlatformOwner\)/);
  assert.doesNotMatch(edge, /!TENANT_ISOLATION_RELEASED[\s\S]{0,400}isTenantSensitiveAction/);
  assert.doesNotMatch(edge, /TENANT_SCOPE_UNCERTIFIED_ACTIONS/);
  assert.match(tenantPermissions, /return action\.startsWith\("admin-"\) \|\| action\.startsWith\("erp-"\)/);
  assert.match(tenantPermissions, /return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
  assert.doesNotMatch(edge, /TENANT_ISOLATION_RELEASED && actor\.profile\.role !== "owner"/);
  for (const action of [
    "admin-list-orders", "admin-list-products", "admin-save-product", "admin-upload-product-photo", "admin-set-permissions",
    "erp-list-recipes", "erp-save-product-modifier", "erp-save-recipe-substitution",
    "erp-list-settlements", "erp-create-fiscal-period", "erp-save-tax-setting",
    "erp-list-branches", "erp-list-branch-settings", "erp-save-branch", "erp-save-assignment", "erp-list-refunds", "erp-process-refund",
    "erp-overview", "erp-list-audit-logs",
  ]) {
    assert.ok(edge.includes(\`"\${action}"\`), \`missing fail-closed action: \${action}\`);
  }
  assert.match(edge, /Akses sementara ditutup sampai tindakan ini memiliki sertifikasi isolasi tenant\/cabang tersendiri\./);
});


test("generic owner role cannot grant platform-wide bypass without allowlisted identity", () => {
  assert.match(edge, /isPlatformOwnerIdentity\(\{ userId: userData\.user\.id, profileRole: profile\.role, profileIsActive: profile\.is_active, appMetadata: userData\.user\.app_metadata, allowlistedUserIds: PLATFORM_OWNER_USER_IDS \}\)/);
  assert.match(edge, /isPlatformOwnerIdentity\(\{ userId: actor\.user\.id, profileRole: actor\.profile\.role, profileIsActive: actor\.profile\.is_active, appMetadata: actor\.user\.app_metadata, allowlistedUserIds: PLATFORM_OWNER_USER_IDS \}\)/);
  assert.match(tenantPermissions, /input\.appMetadata\?\.platform_owner === true/);
  assert.match(edge, /\.from\("tenant_memberships"\)/);
  assert.match(edge, /\.select\("tenant_id,role,permissions,status"\)/);
  assert.match(edge, /\.eq\("status", "active"\)/);
  assert.match(edge, /resolveTenantScopedPermissions\(memberships\)/);
  assert.match(edge, /admin\.from\("admin_profiles"\)\.select\("role,is_active,display_name,username"\)/);
  assert.doesNotMatch(edge, /admin\.from\("admin_profiles"\)\.select\("role,is_active,display_name,permissions,username"\)/);
  assert.match(edge, /actor\.profile\.permissions\.includes\("\*"\)/);
  assert.doesNotMatch(edge, /if\s*\(actor\.profile\.role\s*===\s*"owner"\)/);
  assert.doesNotMatch(edge, /if\s*\(actor\.profile\.role\s*!==\s*"owner"\)/);
  assert.match(edge, /const actorCanAccessBranch = async \(branchId: string \| null \| undefined\): Promise<boolean> => \{\n    if \(isPlatformOwner\) return true;/);
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false/);
});

test("stock transfers are intra-tenant only, including for platform owners", () => {
  const start = edge.indexOf('if (action === "erp-transition-stock-transfer")');
  const end = edge.indexOf('if (action === "erp-list-stock-counts")', start);
  assert.ok(start >= 0 && end > start, "stock-transfer transition action exists");
  const handler = edge.slice(start, end);
  assert.match(handler, /!sourceTenantId \|\| !destinationTenantId \|\| sourceTenantId !== destinationTenantId/);
  assert.doesNotMatch(handler, /sourceTenantId !== destinationTenantId\s*&&\s*!isPlatformOwner/);
  assert.match(handler, /hasHQPermissionForTenant\("inventory", sourceTenantId\)/);
});;;
