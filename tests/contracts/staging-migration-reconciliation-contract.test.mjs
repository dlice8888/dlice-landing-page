import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/staging-migration-reconciliation.yml", import.meta.url), "utf8");

test("migration reconciliation is manual, staging-only and read-only", () => {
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

test("next approved Staging migration provenance is pinned to 182 sources, 182 applied, zero pending", () => {
  for (const value of [
    'source_count}" == "182"',
    'applied_count}" == "182"',
    'pending_count}" == "0"',
    'remote_only_count}" == "0"',
    "20261129133000_pos_single_cash_tender_allocation.sql",
    "20261222130443_20261222183000_reseller_cutoff_provisional_finalization.sql",
    "20261222144721_dlc_hq_shared_daily_sku_capacity.sql",
    "20261223160000_reseller_payment_lifecycle_settlement_finance.sql",
    "20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql",
    "20261129172425",
    "20261129172429",
    "20261129172431",
    "20261208141450",
    "20261208144511",
    "20261211131231",
    "Supabase migration repair executed: no",
    "DDL/schema mutation executed: no",
  ]) assert.ok(workflow.includes(value), "missing current migration reconciliation assertion: " + value);
});

test("migration list evidence is sanitized and retained as a workflow artifact", () => {
  assert.match(workflow, /staging-migrations-readonly\.txt/);
  assert.match(workflow, /staging-migration-history-reconciliation-/);
  assert.match(workflow, /retention-days: 30/);
});
