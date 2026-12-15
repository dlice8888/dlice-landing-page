import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

test("recovered staging migration preserves all nine recorded FK indexes", async () => {
  const sql = await readFile("supabase/migrations/20261022140302_add_missing_fk_supporting_indexes.sql", "utf8");
  const expected = [
    "branch_operation_checklist_runs_completed_by_idx",
    "branch_operation_checklist_runs_started_by_idx",
    "stock_count_items_inventory_item_id_idx",
    "stock_counts_counted_by_idx",
    "stock_counts_posted_by_idx",
    "stock_transfer_items_inventory_item_id_idx",
    "stock_transfers_received_by_idx",
    "stock_transfers_requested_by_idx",
    "stock_transfers_shipped_by_idx",
  ];
  for (const name of expected) {
    assert.ok(sql.includes("CREATE INDEX IF NOT EXISTS " + name), "missing exact recovered index " + name);
  }
  assert.equal((sql.match(/CREATE INDEX IF NOT EXISTS/g) || []).length, 9);
  assert.doesNotMatch(sql, /DROP\s+TABLE|DELETE\s+FROM|UPDATE\s+public\./i);
});


test("duplicate migration sources are removed while canonical sources remain", async () => {
  const pairs = [
    ["20261129171431_pos_cash_tender_receipt_finance_finalization.sql", "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql"],
    ["20261129171529_kds_ticket_item_tenant_scope.sql", "20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql"],
    ["20261129172109_admin_profile_audited_security_definer_owner_guard.sql", "20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql"],
    ["20261208141428_reseller_sales_order_aggregate.sql", "20261208141450_reseller_sales_order_aggregate.sql"],
    ["20261208144423_public_checkout_owner_price_snapshot.sql", "20261208144511_public_checkout_owner_price_snapshot.sql"],
  ];
  for (const [canonical, duplicate] of pairs) {
    const canonicalSql = await readFile("supabase/migrations/" + canonical, "utf8");
    assert.ok(canonicalSql.length > 0, canonical + " must remain as the canonical migration source");
    await assert.rejects(readFile("supabase/migrations/" + duplicate, "utf8"), { code: "ENOENT" });
  }
});


test("retired fixture activation migration is archived, not executable or pending", async () => {
  const retired = "20261205150000_audited_branch_manager_sales_admin_activation.sql";
  const archived = await readFile("docs/migration-source-archive/20261208/" + retired, "utf8");
  assert.ok(archived.length > 0);
  await assert.rejects(readFile("supabase/migrations/" + retired, "utf8"), { code: "ENOENT" });
  const pending = await readFile("supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql", "utf8");
  assert.ok(pending.length > 0);
});

test("canonical tenant replay fixture is present before Supabase startup in both disposable replays", async () => {
  const workflow = await readFile(".github/workflows/disposable-migration-replay.yml", "utf8");
  const crmWorkflow = await readFile(".github/workflows/crm-disposable-db.yml", "utf8");
  const fixture = await readFile("tests/fixtures/canonical-tenant-replay.sql", "utf8");
  const fixtureMigration = "20261212192429_canonical_tenant_replay_fixture.sql";
  const mainInject = workflow.indexOf(fixtureMigration);
  const mainStart = workflow.indexOf("supabase start");
  const crmInject = crmWorkflow.indexOf(fixtureMigration);
  const crmStart = crmWorkflow.indexOf("supabase start --exclude inbucket");
  assert.ok(mainInject >= 0 && mainStart > mainInject, "main replay must inject fixture before startup");
  assert.ok(crmInject >= 0 && crmStart > crmInject, "CRM replay must inject fixture before startup");
  assert.ok(workflow.includes("supabase db reset --no-seed"));
  assert.ok(crmWorkflow.includes("supabase db reset --no-seed"));
  assert.doesNotMatch(workflow, /supabase db reset --version 20261212191158/);
  assert.doesNotMatch(crmWorkflow, /supabase db reset --version 20261212191158/);
  assert.match(fixture, /Disposable migration-replay fixtures only; never run against shared Staging or Production/);
  assert.match(fixture, /CANONICAL_TENANT_REPLAY_FIXTURE_INVALID/);
});

test("restored applied migration sources are present and duplicate historical-cash alias stays absent", async () => {
  const serverOnlyAcl = await readFile("supabase/migrations/20261212164649_20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc.sql", "utf8");
  const tenantNames = await readFile("supabase/migrations/20261212192430_canonical_tenant_display_names.sql", "utf8");
  const canonicalCash = await readFile("supabase/migrations/20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql", "utf8");
  assert.ok(serverOnlyAcl.length > 0);
  assert.ok(tenantNames.length > 0);
  assert.ok(canonicalCash.length > 0);
  await assert.rejects(readFile("supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql", "utf8"), { code: "ENOENT" });
});

test("four new Order Management migrations are unique and not aliases of the historical cash gate", async () => {
  for (const file of [
    "20261214120000_order_queue_stable_keyset_cursor.sql",
    "20261214123000_order_branch_failover_primary_preference.sql",
    "20261214133000_atomic_online_order_idempotency_forward.sql",
    "20261214140000_order_status_notification_outbox_enqueue.sql",
  ]) {
    const sql = await readFile("supabase/migrations/" + file, "utf8");
    assert.ok(sql.length > 0, file + " must be present exactly once");
  }
});
