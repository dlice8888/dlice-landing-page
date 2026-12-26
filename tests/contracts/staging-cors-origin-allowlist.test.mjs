import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const source = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");

test("CORS origin allowlist is server-configured and exact-match only", () => {
  assert.match(source, /Deno\.env\.get\("DLICE_ALLOWED_ORIGINS"\)/);
  assert.match(source, /return configuredOrigins\.has\(origin\)/);
  assert.match(source, /if \(origin && !isAllowedOrigin\(origin\)\) return fail\("Origin tidak diizinkan\.", 403, origin\)/);
  assert.doesNotMatch(source, /VERIFIED_STAGING_ORIGIN|STAGING_SUPABASE_URL/);
});

test("runtime CORS probes target the exact Staging project and retain foreign-origin denial", () => {
  assert.match(workflow, /FUNCTION_URL: https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co\/functions\/v1\/dlice-orders/);
  assert.match(workflow, /ALLOWED_ORIGIN: https:\/\/dlice-landing-page-git-staging-dlice8888-7332\.vercel\.app/);
  assert.match(workflow, /FOREIGN_ORIGIN: https:\/\/cors-probe-foreign\.invalid/);
  assert.match(workflow, /foreign_status.*== "403"/);
  assert.match(workflow, /foreign_acao/);
});
