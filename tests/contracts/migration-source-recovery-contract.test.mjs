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
  const master = await readFile(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  const replayScript = await readFile("scripts/qa/disposable-migration-replay.sh", "utf8");
  const fixture = await readFile("tests/fixtures/canonical-tenant-replay.sql", "utf8");
  const fixtureMigration = "20261212192429_canonical_tenant_replay_fixture.sql";
  const mainInject = replayScript.indexOf(fixtureMigration);
  const mainStart = replayScript.indexOf("supabase start");
  const crmStartAt = master.indexOf("  crm-disposable-replay:");
  const crmEndAt = master.indexOf("  stock-transfer-tenant-boundary:", crmStartAt);
  const crmJob = master.slice(crmStartAt, crmEndAt);
  const crmInject = crmJob.indexOf(fixtureMigration);
  const crmStart = crmJob.indexOf("supabase start --exclude inbucket");
  assert.ok(mainInject >= 0 && mainStart > mainInject, "main replay script must inject fixture before startup");
  assert.ok(crmStartAt >= 0 && crmEndAt > crmStartAt && crmInject >= 0 && crmStart > crmInject, "CRM master job must inject fixture before startup");
  assert.ok(replayScript.includes("supabase db reset --no-seed"));
  assert.ok(crmJob.includes("supabase db reset --no-seed"));
  assert.doesNotMatch(replayScript, /supabase db reset --version 20261212191158/);
  assert.doesNotMatch(crmJob, /supabase db reset --version 20261212191158/);
  assert.match(fixture, /Disposable migration-replay fixtures only; never run against shared Staging or Production/);
  assert.match(fixture, /CANONICAL_TENANT_REPLAY_FIXTURE_INVALID/);
});
