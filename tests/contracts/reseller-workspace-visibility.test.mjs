import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const html = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("server grants reseller workspace only from a scoped reseller tenant", () => {
  const start = edge.indexOf('if (action === "erp-list-branches")');
  const end = edge.indexOf("\\n  if (action === ", start + 5);
  const action = edge.slice(start, end);
  assert.match(action, /if\(!isOwner&&ids\.length\)/);
  assert.match(action, /eq\("account_type","reseller"\)/);
  assert.match(action, /resellerWorkspaceAllowed=!resellerTenants\.error&&!!resellerTenants\.data\?\.length/);
  assert.match(action, /resellerWorkspaceAllowed\},200,origin/);
});

test("reseller tenant receives only reseller navigation; other staff cannot see it", () => {
  assert.match(html, /function allowedNav\(item\)\{if\(profile\?\.resellerWorkspaceAllowed===true\)return item\[0\]==='resellerOrders';if\(item\[0\]==='resellerOrders'\)return isOwner\(\);/);
  assert.doesNotMatch(html, /function allowedNav\(item\)\{if\(item\[0\]==='resellerOrders'\)return true/);
  assert.match(html, /profile=\{\.\.\.profile,resellerWorkspaceAllowed:d\.resellerWorkspaceAllowed===true\};buildNav\(\)/);
});

test("operational login still uses the server admin-login action and does not trust browser role claims", () => {
  assert.match(html, /action:'admin-login'/);
  assert.match(edge, /if \(action === "admin-login"\)/);
  assert.match(edge, /auth\.signInWithPassword/);
  assert.match(edge, /getAdmin = async/);
});
