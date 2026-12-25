import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");

test("migration reconciliation is manual, Staging-only and read-only", () => {
  for (const value of [
    "workflow_dispatch:",
    "confirm_read_only_reconciliation:",
    "default: false",
    "github.ref == 'refs/heads/staging'",
    "environment: staging",
    "https://higoadrzxnhzbbwhdbmh.supabase.co",
    "SUPABASE_ACCESS_TOKEN",
    "SUPABASE_DB_PASSWORD",
    "supabase migration list --remote",
  ]) assert.ok(workflow.includes(value), "missing read-only migration guard: " + value);
  assert.ok(!workflow.includes("supabase migration repair"));
  assert.ok(!workflow.includes("supabase migration up"));
  assert.ok(!workflow.includes("supabase db push"));
  assert.ok(!/INSERT\s+INTO\s+supabase_migrations\.schema_migrations|UPDATE\s+supabase_migrations\.schema_migrations|DELETE\s+FROM\s+supabase_migrations\.schema_migrations/i.test(workflow));
});

test("current Staging provenance is reconciled as 182 sources, 180 applied, two known pending, zero remote-only", () => {
  for (const value of [
    'source_count}" == "182"',
    'applied_count}" == "180"',
    'pending_count}" == "2"',
    'remote_only_count}" == "0"',
    "20261129133000_pos_single_cash_tender_allocation.sql",
    "20261222130443_20261222183000_reseller_cutoff_provisional_finalization.sql",
    "20261222144721",
    "20261223160000",
    "20261224120000",
    "expected_pending_versions",
    "source-reconciled-two-hosted-migrations-pending",
    "e6_ready=false",
    "Supabase migration repair executed: no",
    "Hosted migration apply executed: no",
    "DDL/schema mutation executed: no",
  ]) assert.ok(workflow.includes(value), "missing current migration reconciliation assertion: " + value);
});

test("migration list evidence is retained as a sanitized workflow artifact", () => {
  assert.match(workflow, /staging-migrations-readonly\.txt/);
  assert.match(workflow, /staging-migration-history-reconciliation-/);
  assert.match(workflow, /retention-days: 30/);
});
