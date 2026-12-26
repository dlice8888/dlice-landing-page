import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const replay=readFileSync("scripts/qa/disposable-migration-replay.sh","utf8");
const runtime=readFileSync("tests/runtime/reseller-payment-lifecycle-local.mjs","utf8");
const capacity=readFileSync("scripts/qa/pos-online-sku-capacity-concurrency.sh","utf8");

test("DLC-HQ capacity concurrency is included but blocked when its migration is absent",()=>{
  assert.match(replay,/if \[\[ -f "\$GITHUB_WORKSPACE\/supabase\/migrations\/20261222144721_dlc_hq_shared_daily_sku_capacity\.sql" \]\]; then/);
  assert.match(replay,/pos-online-sku-capacity-concurrency\.sh/);
  assert.match(replay,/BLOCKED: POS capacity concurrency requires Domain 02 migration/);
  assert.match(capacity,/LOCAL_DB_URL/);
  assert.match(capacity,/idempotency/i);
});

test("reseller payment lifecycle runs only when its Domain 11 migration is present",()=>{
  assert.match(replay,/if \[\[ -f "\$GITHUB_WORKSPACE\/supabase\/migrations\/20261223160000_reseller_payment_lifecycle_settlement_finance\.sql" \]\]; then/);
  assert.match(replay,/LOCAL_SUPABASE_DISPOSABLE_CONFIRMED=yes/);
  assert.match(replay,/tests\/runtime\/reseller-payment-lifecycle-local\.mjs/);
  assert.match(replay,/BLOCKED: reseller payment runtime requires Domain 11 migration/);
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
  assert.match(runtime,/refusing.*hosted|non-local Supabase project/i);
});
