import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/staging-migration-history-repair.yml", import.meta.url), "utf8");

test("migration history repair is manual, staging-only, and explicitly approved", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_history_repair:[\\s\\S]*?default: false/);
  assert.match(workflow, /github\\.ref == 'refs\\/heads\\/staging'/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /https:\\/\\/higoadrzxnhzbbwhdbmh\\.supabase\\.co/);
  assert.match(workflow, /SUPABASE_ACCESS_TOKEN/);
  assert.ok(workflow.includes("SUPABASE_DB_PASSWORD: ${{ secrets.STAGING_DB_PASSWORD }}"));
  assert.doesNotMatch(workflow, /push:|pull_request:|target: production/i);
});

test("repair uses the official CLI for exactly the five retired remote-only versions", () => {
  assert.match(workflow, /supabase\\/setup-cli@46f7f98c7f948ad727d22c1e67fab04c223a0520/);
  assert.match(workflow, /version: 3\\.5\\.0/);
  assert.match(workflow, /migration repair/);
  assert.match(workflow, /supabase link --project-ref higoadrzxnhzbbwhdbmh/);
  assert.match(workflow, /--status reverted/);
  assert.doesNotMatch(workflow, /--remote=/);
  for (const version of ["20261129172425", "20261129172429", "20261129172431", "20261208141450", "20261208144511"]) {
    assert.ok(workflow.includes(version));
  }
  assert.doesNotMatch(workflow, /migration up|db push|migration repair[^\\n]*20261205150000/);
});

test("workflow reconciles 134 sources to 132 applied plus two pending, without schema DDL", () => {
  assert.match(workflow, /expected_source_count=134/);
  assert.match(workflow, /20261129133000_pos_single_cash_tender_allocation\\.sql/);
  assert.match(workflow, /20261209030000_retire_legacy_staging_tenant_branch_labels\\.sql/);
  assert.match(workflow, /remote_count.*132|remote_count.*== "\\132"/);
  assert.match(workflow, /local_only_count.*== "2"/);
  assert.match(workflow, /remote_only_count.*== "0"/);
  assert.match(workflow, /Schema DDL executed: no/);
  assert.match(workflow, /Release gates changed: no/);
});
