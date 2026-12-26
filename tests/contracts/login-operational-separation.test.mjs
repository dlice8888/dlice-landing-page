import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const login = await readFile(new URL("../../login.html", import.meta.url), "utf8");
const erp = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const landing = await readFile(new URL("../../index.html", import.meta.url), "utf8");

test("Landing Page operational entry links to a dedicated deferred login page", () => {
  assert.match(landing, /href="login\.html"[^>]*>Login Operasional/);
  assert.match(login, /<title>Login · D’Lice Operasional/);
  assert.match(login, /AUTH BELUM DIAKTIFKAN/);
  assert.doesNotMatch(login, /type="password"|type="email"|action:"admin-login"|auth\.setSession/);
});

test("ERP is a separate fixture-only preview surface while Auth remains deferred", () => {
  assert.match(erp, /id="previewSwitcher"/);
  assert.match(erp, /const ERP_PREVIEW_ONLY=true/);
  assert.match(erp, /if\(ERP_PREVIEW_ONLY\)throw new Error\('Mode pratinjau/);
  assert.doesNotMatch(erp, /id="loginForm"|createClient\s*\(|supabase\.auth\.getSession/);
  assert.match(erp, /href="login.html"/);
  assert.match(erp, /document\.querySelectorAll\('#app button:not\(\[data-view\]\),#app input,#app select,#app textarea'\)/);
});

test("Preview role selection is not an authentication or authorization grant", () => {
  assert.match(erp, /if\(ERP_PREVIEW_ONLY\)return \(profile\?\.previewWorkspaces\|\|\[\]\)\.includes\(item\[0\]\)/);
  assert.match(erp, /function selectPreviewPosition\(code\)/);
  assert.match(erp, /const selected=getPreviewPosition\(code\);if\(!selected\)return;/);
});
