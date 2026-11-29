import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import { spawnSync } from "node:child_process";
import vm from "node:vm";

const fail = (message) => { console.error("FAIL:", message); process.exitCode = 1; };
const pass = (message) => console.log("PASS:", message);
const read = (file) => fs.readFileSync(file, "utf8");

for (const file of ["index.html", "admin.html", "track.html", "erp.html"]) {
  if (!fs.existsSync(file)) { fail(`Missing ${file}`); continue; }
  const html = read(file);
  if (!html.toLowerCase().includes("<!doctype html")) fail(`${file}: missing doctype`);
  const scripts = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)];
  for (let i = 0; i < scripts.length; i++) {
    const attrs = scripts[i][1] || "";
    const body = scripts[i][2] || "";
    if (/\bsrc\s*=/.test(attrs) || !body.trim()) continue;
    try {
      if (/\btype\s*=\s*["']module["']/i.test(attrs)) {
        const dir = fs.mkdtempSync(path.join(os.tmpdir(), "dlice-js-check-"));
        const tempFile = path.join(dir, "inline-module.mjs");
        try {
          fs.writeFileSync(tempFile, body, "utf8");
          const result = spawnSync(process.execPath, ["--check", tempFile], { encoding: "utf8" });
          if (result.status !== 0) fail(`${file} inline module ${i + 1}: ${result.stderr || result.stdout}`);
        } finally { fs.rmSync(dir, { recursive: true, force: true }); }
      } else {
        new vm.Script(body, { filename: `${file}#inline-script-${i + 1}` });
      }
    } catch (error) { fail(`${file} inline script ${i + 1}: ${error.message}`); }
  }
  pass(`${file}: HTML and inline JavaScript syntax checked`);
}

for (const file of ["assets/js/funnel-analytics.js"]) {
  try { new vm.Script(read(file), { filename: file }); pass(`${file}: JavaScript syntax checked`); }
  catch (error) { fail(`${file}: ${error.message}`); }
}

try {
  const config = JSON.parse(read("vercel.json"));
  if (!Array.isArray(config.headers) || !config.headers.length) fail("vercel.json has no security headers");
  else pass("vercel.json parses and includes security headers");
} catch (error) { fail(`vercel.json: ${error.message}`); }

const edge = read("supabase/functions/dlice-orders/index.ts");
for (const [label, pattern] of [
  ["no hard-coded production Supabase URL fallback", /const SUPABASE_URL = Deno\.env\.get\("SUPABASE_URL"\);/],
  ["server-side admin login action", /action === "admin-login"/],
  ["tracking rate limit", /consumeRateLimit\("track-order-by-code"/],
  ["database-backed rate limit RPC", /admin\.rpc\("consume_rate_limit"/],
  ["privacy-preserving funnel event action", /action === "record-funnel-event"/],
  ["atomic payment verification RPC", /admin\.rpc\("pos_transition_order_state_atomic"[\s\S]*?p_domain:"payment"/],
  ["atomic operational status RPC", /admin\.rpc\("pos_transition_order_state_atomic"[\s\S]*?p_domain:"order"/],
  ["atomic POS order fulfillment RPC", /admin\.rpc\("pos_create_order_with_fulfillment_atomic"/],
  ["atomic initial owner bootstrap RPC", /admin\.rpc\("dlice_bootstrap_initial_owner"/],
  ["atomic tenant creation RPC", /admin\.rpc\("dlice_create_tenant_with_owner"/],
  ["Owner-authenticated tenant catalog publication action", /action === "erp-publish-product-catalog"/],
  ["catalog publication derives actor from verified session", /p_actor_user_id: actor\.user\.id/],
  ["catalog publication requires tenant owner membership", /membership\?\.role !== "tenant_owner"/],
  ["catalog publication uses atomic RPC", /admin\.rpc\("publish_product_catalog"/],
  ["catalog publication revalidates active global products", /from\("products"\)[\s\S]*activeProductsError[\s\S]*!product\.is_active/],
]) {
  if (pattern.test(edge)) pass(label); else fail(label);
}
if (/service_role\s*[:=]\s*["'][^"']+["']/i.test(edge)) fail("possible hard-coded service-role credential");
else pass("no obvious hard-coded service-role credential pattern");

for (const file of [
  "supabase/migrations/20261019183939_add_free_rate_limiting.sql",
  "supabase/migrations/20261019184047_add_privacy_preserving_funnel_metrics.sql"
]) {
  try {
    const sql = read(file);
    if (!/enable row level security/i.test(sql)) fail(`${file}: RLS not enabled`);
    if (!/revoke all.*anon.*authenticated/is.test(sql)) fail(`${file}: public role revocation missing`);
    pass(`${file}: RLS and grants markers checked`);
  } catch (error) { fail(`${file}: ${error.message}`); }
}
for (const file of [
  "supabase/migrations/20261019185240_atomic_payment_verification.sql",
  "supabase/migrations/20261019185629_atomic_operational_status_changes.sql",
  "supabase/migrations/20261129104911_20261128103500_order_state_transition_atomic.sql",
  "supabase/migrations/20261129104914_20261128104000_pos_sale_fulfillment_types.sql", 
  "supabase/migrations/20261129170000_catalog_publication_active_product_guard.sql"
]) {
  try {
    const sql = read(file);
    if (!/revoke all on function/i.test(sql) || !/from public,\s*anon,\s*authenticated/i.test(sql)) fail(`${file}: function execute revocation missing`);
    if (!/grant execute on function/i.test(sql) || !/to service_role/i.test(sql)) fail(`${file}: service_role execute grant missing`);
    pass(`${file}: RPC grants checked`);
  } catch (error) { fail(`${file}: ${error.message}`); }
}

if (process.exitCode) process.exit(process.exitCode);
console.log("Quality checks completed.");
