import assert from "node:assert/strict";

const baseUrl = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const email = (process.env.STAGING_IT_IDENTITY_EMAIL || "").trim().toLowerCase();

assert.equal(baseUrl, "https://higoadrzxnhzbbwhdbmh.supabase.co",
  "Refusing to provision an identity outside the approved staging project.");
assert.ok(serviceRoleKey, "Missing STAGING_SUPABASE_SERVICE_ROLE_KEY.");
assert.ok(/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email), "A valid unique identity email is required.");

const authHeaders = {
  apikey: serviceRoleKey,
  authorization: `Bearer ${serviceRoleKey}`,
  "content-type": "application/json",
};

async function authAdmin(path, init = {}) {
  const response = await fetch(`${baseUrl}/auth/v1/admin/${path}`, {
    ...init,
    headers: { ...authHeaders, ...(init.headers || {}) },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(`Supabase Auth Admin request failed with HTTP ${response.status}; no credentials were logged.`);
  }
  return body;
}

async function readRows(table, userId) {
  const url = new URL(`/rest/v1/${table}`, baseUrl);
  url.searchParams.set("select", "user_id");
  url.searchParams.set("user_id", `eq.${userId}`);
  const response = await fetch(url, {
    headers: { apikey: serviceRoleKey, authorization: `Bearer ${serviceRoleKey}` },
  });
  if (!response.ok) {
    throw new Error(`Unable to verify Auth-only postcondition for ${table}: HTTP ${response.status}.`);
  }
  const rows = await response.json();
  assert.ok(Array.isArray(rows), `${table} verification must return an array.`);
  return rows;
}

const listing = await authAdmin("users?page=1&per_page=1000", { method: "GET" });
const existingUsers = Array.isArray(listing.users) ? listing.users : [];
const duplicate = existingUsers.find((user) =>
  String(user.email || "").toLowerCase() === email ||
  user.user_metadata?.username === "STAGING_IT"
);
assert.equal(duplicate, undefined,
  "A STAGING_IT identity or matching email already exists. No existing account was modified.");

const created = await authAdmin("users", {
  method: "POST",
  body: JSON.stringify({
    email,
    email_confirm: true,
    user_metadata: { username: "STAGING_IT", display_name: "STAGING_IT" },
    app_metadata: { platform_owner: false },
  }),
});
const user = created.user || created;
assert.ok(user.id, "Supabase Auth Admin did not return a user ID.");
assert.equal(user.user_metadata?.username, "STAGING_IT");
assert.equal(typeof user.app_metadata?.platform_owner, "boolean");
assert.equal(user.app_metadata.platform_owner, false);

const [profiles, memberships, assignments] = await Promise.all([
  readRows("admin_profiles", user.id),
  readRows("tenant_memberships", user.id),
  readRows("branch_assignments", user.id),
]);
assert.equal(profiles.length, 0, "STAGING_IT must not have an admin profile.");
assert.equal(memberships.length, 0, "STAGING_IT must not have a tenant membership.");
assert.equal(assignments.length, 0, "STAGING_IT must not have a branch assignment.");

const result = {
  status: "PASS",
  identity: "STAGING_IT",
  user_id: user.id,
  platform_owner_type: typeof user.app_metadata.platform_owner,
  platform_owner: user.app_metadata.platform_owner,
  admin_profile_count: profiles.length,
  tenant_membership_count: memberships.length,
  branch_assignment_count: assignments.length,
  next_step: "Add this user_id as STAGING_IT_USER_ID in the protected GitHub staging environment.",
};
console.log(JSON.stringify(result));
