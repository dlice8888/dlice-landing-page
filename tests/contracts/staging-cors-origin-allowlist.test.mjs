import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const s=workflow.indexOf("  cors-probes:");
const e=workflow.indexOf("  cashier-access-verification:",s+1);
assert.ok(s>=0&&e>s);
const job=workflow.slice(s,e);
test("master workflow probes exact allowed, foreign and absent CORS origins",()=>{
 assert.match(job,/FUNCTION_URL: https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co\/functions\/v1\/dlice-orders/);
 assert.match(job,/ALLOWED_ORIGIN: https:\/\/dlice-landing-page-git-staging-dlice8888-7332\.vercel\.app/);
 assert.match(job,/FOREIGN_ORIGIN: https:\/\/cors-probe-foreign\.invalid/);
 assert.match(job,/foreign_status.*403|\[\[ \"\$foreign_status\" == \"403\" \]\]/);
 assert.match(job,/allowed_acao.*ALLOWED_ORIGIN|\[\[ \"\$allowed_acao\" == \"\$ALLOWED_ORIGIN\" \]\]/);
 assert.match(job,/absent_acao/);
 assert.doesNotMatch(job,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
});
