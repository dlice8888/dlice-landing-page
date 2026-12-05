import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const paths = [
  "../../supabase/migrations/20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql",
  "../../supabase/migrations/20261204173137_finance_prior_period_adjustment_approval_and_posting.sql",
  "../../supabase/migrations/20261204194610_enforce_historical_cash_materiality_at_posting.sql",
];

test("all three applied historical cash/Finance migration sources are restored", async () => {
  const [cash, approval, materiality] = await Promise.all(
    paths.map((path) => readFile(new URL(path, import.meta.url), "utf8"))
  );
  assert.match(cash, /POS_HISTORICAL_FISCAL_PERIOD_MISSING/);
  assert.match(cash, /POS_HISTORICAL_FISCAL_PERIOD_AMBIGUOUS/);
  assert.match(approval, /prior_period_adjustment/i);
  assert.match(approval, /approval/i);
  assert.match(materiality, /materiality/i);
  assert.match(materiality, /posted/i);
});

test("provenance repair never edits Supabase migration history or relaxes release gates", async () => {
  const [cash, approval, materiality] = await Promise.all(
    paths.map((path) => readFile(new URL(path, import.meta.url), "utf8"))
  );
  for (const sql of [cash, approval, materiality]) {
    assert.doesNotMatch(sql, /INSERT\s+INTO\s+supabase_migrations\.schema_migrations/i);
    assert.doesNotMatch(sql, /UPDATE\s+supabase_migrations\.schema_migrations/i);
    assert.doesNotMatch(sql, /DELETE\s+FROM\s+supabase_migrations\.schema_migrations/i);
    assert.doesNotMatch(sql, /TENANT_ISOLATION_RELEASED\s*=\s*true/i);
    assert.doesNotMatch(sql, /PUBLIC_TENANT_ROUTING_RELEASED\s*=\s*true/i);
  }
});
