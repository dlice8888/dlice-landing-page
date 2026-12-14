import assert from "node:assert/strict";
import { tokenForExistingUser } from "../../tests/runtime/staging-passwordless-auth.mjs";

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

async function getRows(baseUrl, serviceRoleKey, path) {
  const response = await fetch(baseUrl.replace(/\/+$/, "") + "/rest/v1/" + path, {
    headers: { apikey: serviceRoleKey, Authorization: "Bearer " + serviceRoleKey },
    redirect: "manual",
  });
  const body = await response.json().catch(() => null);
  if (!response.ok || !Array.isArray(body)) throw new Error("staging_fixture_lookup_failed");
  return body;
}

function exactlyOne(rows, label) {
  assert.equal(rows.length, 1, label);
  return rows[0];
}

export async function discoverResellerE6Fixture({ baseUrl, serviceRoleKey }) {
  const target = new URL(String(baseUrl || ""));
  assert.equal(target.protocol, "https:", "Reseller E6 may only target HTTPS Staging.");
  assert.equal(target.hostname, "higoadrzxnhzbbwhdbmh.supabase.co",
    "Refusing to run the Reseller E6 fixture resolver outside the approved Staging project.");
  assert.ok(serviceRoleKey && !String(serviceRoleKey).startsWith("sb_publishable_"),
    "A protected staging service-role key is required for fixture discovery.");
  const resellerTenant = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "tenants?select=id,slug,account_type,status&slug=eq.staging-reseller&account_type=eq.reseller"),
  "Expected one dedicated Reseller staging tenant.");
  assert(["active", "trial"].includes(resellerTenant.status));
  const internalTenant = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "tenants?select=id,slug,status&slug=eq.dlice-default"),
  "Expected one D’Lice Internal tenant.");
  const isolationTenant = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "tenants?select=id,slug,status&slug=eq.staging-isolation"),
  "Expected one separate QA Isolation tenant.");
  const resellerBranch = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "branches?select=id,tenant_id,code,status&tenant_id=eq." + resellerTenant.id + "&code=eq.STAGING-RESELLER-01"),
  "Expected one Reseller QA branch.");
  const internalHqBranch = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "branches?select=id,tenant_id,code,status&tenant_id=eq." + internalTenant.id + "&code=eq.DLC-HQ"),
  "Expected one D’Lice Internal Head Office branch.");
  const isolationBranch = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "branches?select=id,tenant_id,code,status&tenant_id=eq." + isolationTenant.id + "&code=eq.STAGING-ISOLATION-01"),
  "Expected one QA Isolation branch.");
  const cashierPosition = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "job_positions?select=id,code,is_active,default_permissions&code=eq.cashier&is_active=eq.true"),
  "Expected one active Cashier job position.");
  const financePosition = exactlyOne(await getRows(baseUrl, serviceRoleKey,
    "job_positions?select=id,code,is_active,default_permissions,is_head_office&code=eq.finance_controller&is_active=eq.true"),
  "Expected one active Finance Controller job position.");
  assert.equal(resellerBranch.status, "active");
  assert.equal(internalHqBranch.status, "active");
  assert.equal(isolationBranch.status, "active");
  assert.deepEqual(cashierPosition.default_permissions, ["pos"]);
  assert.equal(financePosition.is_head_office, true);
  assert.deepEqual([...financePosition.default_permissions].sort(), ["audit", "finance", "reports"]);
  return {
    tenantId: resellerTenant.id,
    branchId: resellerBranch.id,
    otherTenantBranchId: isolationBranch.id,
    internalTenantId: internalTenant.id,
    internalHqBranchId: internalHqBranch.id,
    cashierPositionId: cashierPosition.id,
    financeControllerPositionId: financePosition.id,
    fixtureLabels: {
      resellerTenantSlug: resellerTenant.slug,
      resellerBranchCode: resellerBranch.code,
      internalTenantSlug: internalTenant.slug,
      financeHeadOfficeBranchCode: internalHqBranch.code,
      isolationTenantSlug: isolationTenant.slug,
      cashierPositionCode: cashierPosition.code,
      financePositionCode: financePosition.code,
    },
  };
}

export async function passwordlessExistingActor({ baseUrl, publicKey, serviceRoleKey, userId }) {
  assert.match(userId, uuidPattern, "Existing staging Auth user ID is required.");
  return tokenForExistingUser({ baseUrl, publicKey, serviceRoleKey, userId });
}

export async function assertRoleIdsAreDistinct({ ownerId, resellerId, cashierId, financeId }) {
  for (const [name, id] of Object.entries({ ownerId, resellerId, cashierId, financeId })) {
    assert.match(id, uuidPattern, name + " must be an existing Auth UUID.");
  }
  assert.equal(new Set([ownerId, resellerId, cashierId, financeId]).size, 4,
    "Owner, Reseller, Cashier and Finance must be four distinct Auth identities.");
}
