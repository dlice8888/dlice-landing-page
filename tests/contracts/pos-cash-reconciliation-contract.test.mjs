import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

test("POS cash reconciliation has a DB close gate and immutable snapshot", async () => {
  const migration = await readFile("supabase/migrations/20261202180000_pos_cash_reconciliation_shift_close_gate.sql", "utf8");
  const edge = await readFile("supabase/functions/dlice-orders/index.ts", "utf8");

  assert.match(migration, /cash_reconciliation_required/);
  assert.match(migration, /cash_reconciliation_count_mismatch/);
  assert.match(migration, /cash_reconciliations_one_snapshot_per_shift/);
  assert.match(migration, /pos_cash_reconciliation_immutable/);
  assert.match(migration, /snapshot_sha256/);
  assert.match(edge, /erp-reconcile-cash-drawer/);
  assert.match(edge, /Rekonsiliasi kas yang cocok wajib ada sebelum shift ditutup/);
  assert.doesNotMatch(migration, /drop table|truncate table|bulk apply/i);
});
