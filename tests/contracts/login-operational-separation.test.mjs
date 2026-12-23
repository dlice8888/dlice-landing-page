import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const login = await readFile(new URL("../../login.html", import.meta.url), "utf8");
const erp = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const landing = await readFile(new URL("../../index.html", import.meta.url), "utf8");

test("Landing Page operational entry links to the dedicated login page", () => {
  assert.match(landing, /href="login\.html"[^>]*>Login Operasional/);
  assert.match(login, /<title>Login Operasional/);
});

test("dedicated login exchanges credentials through server admin-login and stores Supabase session", () => {
  assert.match(login, /action:"admin-login"/);
  assert.match(login, /auth\.setSession/);
  assert.match(login, /location\.replace\("erp\.html"\)/);
  assert.doesNotMatch(login, /service_role|SUPABASE_SERVICE_ROLE_KEY/i);
});

test("ERP requires an authenticated session and logout returns to the dedicated login page", () => {
  assert.match(erp, /if\(!session\)\{location\.replace\('login\.html'\);return;\}/);
  assert.match(erp, /signOut\(\);session=null;profile=null;location\.replace\('login\.html'\)/);
});
