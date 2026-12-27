import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const replay=readFileSync("scripts/qa/disposable-migration-replay.sh","utf8");
const runtime=readFileSync("tests/runtime/reseller-payment-lifecycle-local.mjs","utf8");
const capacity=readFileSync("scripts/qa/pos-online-sku-capacity-concurrency.sh","utf8");
const workflow=readFileSync(".github/workflows/dlice-master-staging-acceptance.yml","utf8");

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
  assert.match(runtime,/paymentRetry\.body\?\.replayed, true/);
  assert.match(runtime,/journalCheck\.body\?\.length, 2/);
  assert.match(runtime,/receiptMutation\.response\.ok/);
});

test("reseller payment runtime requires explicit disposable confirmation and loopback Supabase",()=>{
  assert.match(runtime,/process\.env\.LOCAL_SUPABASE_DISPOSABLE_CONFIRMED !== "yes"/);
  assert.match(runtime,/execFileSync\("npx", \["--yes", "supabase@2\.122\.0", "status"/);
  assert.match(runtime,/\["127\.0\.0\.1", "localhost", "::1"\]/);
  assert.match(runtime,/isServiceRoleKey\(local\.SERVICE_ROLE_KEY\)/);
});

test("CRM and Branch Operations disposable stacks disable unused fixed local SMTP/POP3 ports",()=>{
  for(const name of ["crm-disposable-replay","branch-operations-disposable-replay"]){
    const start=workflow.indexOf(`  ${name}:`);
    assert.ok(start>=0,`missing ${name}`);
    const nextMatch=/\n  [a-z0-9_-]+:/.exec(workflow.slice(start+1));
    const end=nextMatch?start+1+nextMatch.index:workflow.length;
    const block=workflow.slice(start,end);
    assert.match(block,/sed -i .*local_smtp.*enabled = false/);
    assert.match(block,/supabase start --exclude inbucket/);
  }
});
