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


test("three earlier applied duplicate migrations are restored byte-identically from the staging ledger source", async () => {
  const pairs = [
    ["20261129171431_pos_cash_tender_receipt_finance_finalization.sql", "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql"],
    ["20261129171529_kds_ticket_item_tenant_scope.sql", "20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql"],
    ["20261129172109_admin_profile_audited_security_definer_owner_guard.sql", "20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql"],
  ];
  for (const [earlier, later] of pairs) {
    const earlierSql = await readFile("supabase/migrations/" + earlier, "utf8");
    const laterSql = await readFile("supabase/migrations/" + later, "utf8");
    assert.equal(earlierSql, laterSql, earlier + " must match the recovered applied statement exactly");
  }
});
