import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/staging-migration-reconciliation.yml", import.meta.url), "utf8");
const migration = await readFile(new URL("../../supabase/migrations/20261223160000_reseller_payment_lifecycle_settlement_finance.sql", import.meta.url), "utf8");
const resellerEdge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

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

test("canonical Staging migration target is pinned to 182 source files and 182 applied, zero pending after approved migration", () => {
  for (const value of [
    'source_count}" == "182"',
    'applied_count}" == "182"',
    'pending_count}" == "0"',
    'remote_only_count}" == "0"',
    "20261129133000_pos_single_cash_tender_allocation.sql",
    "20261222130443_20261222183000_reseller_cutoff_provisional_finalization.sql",
    "20261223160000_reseller_payment_lifecycle_settlement_finance.sql",
    "20261129172425",
    "20261129172429",
    "20261129172431",
    "20261208141450",
    "20261208144511",
    "20261211131231",
    "Migration history repair executed: no",
    "DDL/schema mutation executed: no",
  ]) assert.ok(workflow.includes(value), "missing canonical migration reconciliation assertion: " + value);
});

test("migration list evidence is sanitized and retained as a workflow artifact", () => {
  assert.match(workflow, /staging-migrations-readonly\.txt/);
  assert.match(workflow, /staging-migration-history-reconciliation-/);
  assert.match(workflow, /retention-days: 30/);
});


test("reseller settlement posts customer advances, never premature revenue", () => {
  assert.ok(migration.includes("'reseller_customer_advance'"));
  assert.ok(migration.includes("'reseller_sales_revenue'"));
  assert.ok(!migration.includes("'reseller_receivable'"));
  assert.ok(migration.includes("CREATE OR REPLACE FUNCTION public.reseller_set_finance_account_mapping_atomic"));
  assert.ok(migration.includes("RESELLER_FINANCE_MAPPING_OWNER_OR_FINANCE_REQUIRED"));
  assert.ok(migration.includes("RESELLER_FINANCE_MAPPING_ACCOUNT_SCOPE_OR_NATURE_INVALID"));
  assert.ok(migration.includes("reseller_finance_account_mapping_set"));
  assert.ok(migration.includes("idempotency_key text NOT NULL CHECK"));
  assert.match(migration, /purpose='reseller_customer_advance'[\s\S]*?account_nature='liability'/);
  assert.match(migration, /purpose='payment_fee_expense'[\s\S]*?account_nature='expense'/);
  assert.match(migration, /gross_amount_idr-v_settlement\.fee_amount_idr/);
  assert.match(migration, /v_bank\.account_name,v_advance\.account_name,v_settlement\.net_amount_idr/);
  assert.match(migration, /v_fee\.account_name,v_advance\.account_name,v_settlement\.fee_amount_idr/);
});

test("reseller fulfillment recognition is separate, tenant-scoped and idempotent", () => {
  for (const value of [
    "CREATE TABLE public.reseller_order_fulfillment_recognitions",
    "UNIQUE (seller_tenant_id, idempotency_key)",
    "UNIQUE (seller_tenant_id, reseller_order_id, fulfillment_reference)",
    "CREATE OR REPLACE FUNCTION public.reseller_recognize_order_fulfillment_atomic",
    "RESELLER_FULFILLMENT_SERVICE_ROLE_REQUIRED",
    "RESELLER_FULFILLMENT_ACTOR_SCOPE_DENIED",
    "RESELLER_FULFILLMENT_ADMIN_PROFILE_REQUIRED",
    "v_order.payment_status <> 'paid'",
    "v_order.fulfillment_status NOT IN ('packed','dispatched')",
    "RESELLER_FULFILLMENT_EXCEEDS_ORDER_TOTAL",
    "a.account_nature='liability'",
    "a.account_nature='revenue'",
    "'reseller_order_fulfillment'",
    "'fulfillment.revenue_recognized'",
    "reseller_fulfillment_recognitions_immutable",
    "remaining_advance_idr",
  ]) assert.ok(migration.includes(value), "missing fulfillment accounting guard: " + value);
  assert.match(migration, /v_recognized_after=v_order\.total_idr THEN 'delivered' ELSE 'dispatched'/);
});

test("payment settlement and fulfillment postings use immutable source references", () => {
  assert.match(migration, /finance_journal_one_active_source_idx[\s\S]*?source_type <> 'reseller_payment_settlement'/);
  assert.match(migration, /finance_journal_reseller_settlement_source_debit_idx[\s\S]*?source_type = 'reseller_payment_settlement'/);
  assert.match(migration, /source_type,source_id,entry_date[\s\S]*?'reseller_order_fulfillment',v_recognition_id/);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.reseller_recognize_order_fulfillment_atomic[\s\S]*?FROM PUBLIC,anon,authenticated/);
});


test("reseller COA mapping edge action uses the audited RPC and approved account natures", () => {
  assert.ok(resellerEdge.includes('purpose==="reseller_customer_advance"?"liability"'));
  assert.ok(resellerEdge.includes('purpose==="reseller_sales_revenue"?"revenue"'));
  assert.ok(resellerEdge.includes('admin.rpc("reseller_set_finance_account_mapping_atomic"'));
  assert.ok(resellerEdge.includes("p_idempotency_key:idempotencyKey"));
  assert.ok(!resellerEdge.includes('purpose==="reseller_receivable"'));
  assert.ok(!/from\("reseller_finance_account_mappings"\)\s*\.upsert/.test(resellerEdge));
});
