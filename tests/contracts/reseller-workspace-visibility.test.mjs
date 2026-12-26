import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const html = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const login = await readFile(new URL("../../login.html", import.meta.url), "utf8");

test("server grants reseller workspace only from a scoped reseller tenant", () => {
  const start = edge.indexOf('if (action === "erp-list-branches")');
  const end = edge.indexOf("\n  if (action === ", start + 5);
  const action = edge.slice(start, end);
  assert.match(action, /if\(!isOwner&&ids\.length\)/);
  assert.match(action, /eq\("account_type","reseller"\)/);
  assert.match(action, /resellerWorkspaceAllowed=!resellerTenants\.error&&!!resellerTenants\.data\?\.length/);
  assert.match(action, /resellerWorkspaceAllowed\},200,origin/);
});

test("preview selector is fixture-only; authenticated reseller navigation remains server-authorized", () => {
  assert.match(html, /function allowedNav\(item\)\{if\(ERP_PREVIEW_ONLY\)return \(profile\?\.previewWorkspaces\|\|\[\]\)\.includes\(item\[0\]\);if\(profile\?\.resellerWorkspaceAllowed===true\)return item\[0\]==='resellerOrders';if\(item\[0\]==='resellerOrders'\)return isOwner\(\);/);
  assert.doesNotMatch(html, /function allowedNav\(item\)\{if\(item\[0\]==='resellerOrders'\)return true/);
  assert.match(html, /profile=\{\.\.\.profile,resellerWorkspaceAllowed:d\.resellerWorkspaceAllowed===true\};buildNav\(\)/);
});

test("Auth stays deferred and browser role claims are never trusted", () => {
  assert.match(login, /AUTH BELUM DIAKTIFKAN/);
  assert.doesNotMatch(login, /action:"admin-login"|auth\.setSession|service_role|SUPABASE_SERVICE_ROLE_KEY/i);
  assert.match(html, /if\(ERP_PREVIEW_ONLY\)throw new Error\('Mode pratinjau/);
});
