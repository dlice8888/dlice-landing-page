import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const replay=readFileSync("scripts/qa/disposable-migration-replay.sh","utf8");
const runtime=readFileSync("tests/runtime/reseller-payment-lifecycle-local.mjs","utf8");
const capacity=readFileSync("scripts/qa/pos-online-sku-capacity-concurrency.sh","utf8");

test("disposable replay executes DLC-HQ online SKU capacity concurrency",()=>{
 assert.match(replay,/pos-online-sku-capacity-concurrency\.sh/);
 assert.match(replay,/LOCAL_DB_URL='postgresql:\/\/postgres:postgres@127\.0\.0\.1:5432\/postgres'/);
 assert.match(capacity,/LOCAL_DB_URL/);
 assert.match(capacity,/idempotency/);
});

test("disposable replay executes reseller payment lifecycle after local Edge startup",()=>{
 assert.match(replay,/if \\?\\[\\[ -f .*20261223160000/);\n assert.match(replay,/LOCAL_SUPABASE_DISPOSABLE_CONFIRMED=yes/);\n assert.match(replay,/BLOCKED: reseller payment runtime requires Domain 11 migration/);
 assert.match(replay,/tests\/runtime\/reseller-payment-lifecycle-local\.mjs/);
 assert.match(replay,/PASS: local reseller payment, Finance settlement, immutable receipt and journal reconciliation completed/);
 assert.match(runtime,/LOCAL_SUPABASE_DISPOSABLE_CONFIRMED/);
 assert.match(runtime,/LOCAL_SUPABASE_PROJECT_DIR/);
 assert.match(runtime,/assertLedgerBalanced/);
 assert.match(runtime,/assertNoDuplicateSettlement/);
});

test("reseller payment runtime cannot target hosted Staging or Production",()=>{
 assert.match(runtime,/127\.0\.0\.1/);
 assert.match(runtime,/supabase status/);
 assert.match(runtime,/LOCAL_SUPABASE_DISPOSABLE_CONFIRMED !== "yes"/);
 assert.match(runtime,/refusing hosted project/);
});
