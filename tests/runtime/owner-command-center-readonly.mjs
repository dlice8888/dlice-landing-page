#!/usr/bin/env node
// Read-only Owner Command Center runtime acceptance on the dedicated Staging project.
// Uses temporary local sessions for existing identities and revokes them after probing.
import assert from "node:assert/strict";
import { tokenForExistingUser, revokeLocalSession } from "./staging-passwordless-auth.mjs";

const base = process.env.STAGING_SUPABASE_URL?.replace(/\/$/, "");
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY;
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const ownerId = process.env.STAGING_OWNER_USER_ID;
const branchManagerId = process.env.STAGING_BRANCH_MANAGER_USER_ID;
const expectedHost = "higoadrzxnhzbbwhdbmh.supabase.co";
const url = new URL(base || "https://invalid.local");
assert.equal(url.protocol, "https:", "Staging URL must use HTTPS");
assert.equal(url.hostname, expectedHost, "Runtime probe must target the dedicated Staging project");
assert.ok(publicKey && !publicKey.startsWith("sb_secret_"), "A public Supabase key is required");
assert.ok(serviceRoleKey, "Staging service-role key is required for temporary existing-user sessions");
assert.ok(ownerId && branchManagerId && ownerId !== branchManagerId, "Distinct existing Owner and Branch Manager identities are required");

const endpoint = base + "/functions/v1/dlice-orders";
const owner = await tokenForExistingUser({ baseUrl: base, publicKey, serviceRoleKey, userId: ownerId });
let branchManager;
try {
  branchManager = await tokenForExistingUser({ baseUrl: base, publicKey, serviceRoleKey, userId: branchManagerId });
  async function invoke(token, action) {
    const headers = { apikey: publicKey, "content-type": "application/json" };
    if (token) headers.authorization = "Bearer " + token;
    const response = await fetch(endpoint, {
      method: "POST",
      headers,
      body: JSON.stringify({ action }),
      redirect: "manual",
    });
    const payload = await response.json().catch(() => null);
    return { status: response.status, payload };
  }

  const noAuth = await invoke(null, "owner-command-center");
  assert.equal(noAuth.status, 401, "Missing session must be rejected before the Owner action");
  const invalid = await invoke("invalid.invalid.invalid", "owner-command-center");
  assert.equal(invalid.status, 401, "Invalid session must be rejected before the Owner action");
  const nonOwner = await invoke(branchManager.accessToken, "owner-command-center");
  assert.equal(nonOwner.status, 403, "Authenticated non-Owner must be denied");

  const ownerResponse = await invoke(owner.accessToken, "owner-command-center");
  assert.equal(ownerResponse.status, 200, "Verified Platform Owner must be allowed");
  const data = ownerResponse.payload;
  for (const key of ["accounts", "memberships", "assignments", "positions", "tenants", "branches"]) {
    assert.ok(Array.isArray(data?.[key]), "Owner response must include array: " + key);
  }
  assert.ok(data.accounts.some((row) => row.user_id === ownerId), "Owner account must appear in account inventory");
  assert.ok(data.positions.length > 0, "Job-position catalogue must be visible");
  assert.ok(data.tenants.length > 0, "Tenant catalogue must be visible");
  assert.ok(data.branches.length > 0, "Branch catalogue must be visible");
  console.log(JSON.stringify({
    probe: "OWNER_COMMAND_CENTER_RUNTIME",
    status: "PASS",
    missingSession: noAuth.status,
    invalidSession: invalid.status,
    nonOwner: nonOwner.status,
    owner: ownerResponse.status,
    counts: {
      accounts: data.accounts.length,
      memberships: data.memberships.length,
      assignments: data.assignments.length,
      positions: data.positions.length,
      tenants: data.tenants.length,
      branches: data.branches.length,
    },
    businessRowsMutated: false,
    secretValuesPrinted: false,
  }));
} finally {
  if (branchManager?.accessToken) await revokeLocalSession({ baseUrl: base, publicKey, accessToken: branchManager.accessToken }).catch(() => false);
  if (owner?.accessToken) await revokeLocalSession({ baseUrl: base, publicKey, accessToken: owner.accessToken }).catch(() => false);
}
