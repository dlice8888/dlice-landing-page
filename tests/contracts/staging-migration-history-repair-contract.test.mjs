import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/staging-migration-history-repair.yml", import.meta.url), "utf8");

test("migration history repair is manual, staging-only, and explicitly approved", () => {
  for (const value of ["workflow_dispatch:", "confirm_history_repair:", "default: false", "github.ref == 'refs/heads/staging'", "environment: staging", "https://higoadrzxnhzbbwhdbmh.supabase.co", "SUPABASE_ACCESS_TOKEN", "SUPABASE_DB_PASSWORD: ${{ secrets.STAGING_DB_PASSWORD }}"]) {
    assert.ok(workflow.includes(value), "missing workflow guard: " + value);
  }
  assert.ok(!workflow.includes("pull_request:"));
  assert.ok(!workflow.includes("target: production"));
});

test("repair uses official CLI for exactly five retired remote-only versions", () => {
  for (const value of ["supabase/setup-cli@46f7f98c7f948ad727d22c1e67fab04c223a0520", "version: 3.5.0", "supabase migration repair", "supabase link --project-ref higoadrzxnhzbbwhdbmh", "--status reverted", "20261129172425", "20261129172429", "20261129172431", "20261208141450", "20261208144511"]) {
    assert.ok(workflow.includes(value), "missing repair contract: " + value);
  }
  assert.ok(!workflow.includes("--remote="));
  assert.ok(!workflow.includes("supabase migration up"));
  assert.ok(!workflow.includes("supabase db push"));
});

test("workflow reconciles 134 sources to 132 applied plus two pending, without schema DDL", () => {
  for (const value of ["expected_source_count=134", "20261129133000_pos_single_cash_tender_allocation.sql", "20261209030000_retire_legacy_staging_tenant_branch_labels.sql", 'remote_count}" == "132"', 'local_only_count}" == "2"', 'remote_only_count}" == "0"', "Schema DDL executed: no", "Release gates changed: no"]) {
    assert.ok(workflow.includes(value), "missing reconciliation contract: " + value);
  }
});
