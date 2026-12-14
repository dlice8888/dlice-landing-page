import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const source = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const workflow = readFileSync(".github/workflows/staging-runtime-cors-probes.yml", "utf8");

test("verified Vercel staging branch origin is allowed only for the exact Staging Supabase project", () => {
  assert.match(source, /STAGING_SUPABASE_URL = "https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co"/);
  assert.match(source, /VERIFIED_STAGING_ORIGIN = "https:\/\/dlice-landing-page-git-staging-dlice8888-7332\.vercel\.app"/);
  assert.match(source, /if \(SUPABASE_URL === STAGING_SUPABASE_URL\) \{\s*configuredOrigins\.add\(VERIFIED_STAGING_ORIGIN\)/);
  assert.match(source, /return configuredOrigins\.has\(origin\)/);
});

test("CORS probes target the verified staging branch and retain foreign-origin denial", () => {
  assert.match(workflow, /ALLOWED_ORIGIN: https:\/\/dlice-landing-page-git-staging-dlice8888-7332\.vercel\.app/);
  assert.match(workflow, /FOREIGN_ORIGIN: https:\/\/cors-probe-foreign\.invalid/);
  assert.match(workflow, /foreign_status.*== "403"/);
  assert.match(workflow, /foreign_acao/);
});
