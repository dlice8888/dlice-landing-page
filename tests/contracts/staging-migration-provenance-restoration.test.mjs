import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createHash } from "node:crypto";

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


const verifiedGitBlobs = [
  ["../../supabase/migrations/20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql", "915dc92b1cc241eba867ccb931ecab67669d25a0"],
  ["../../supabase/migrations/20261204173137_finance_prior_period_adjustment_approval_and_posting.sql", "25f47c726f4c6d2ae0a02346c06194672fe7945a"],
  ["../../supabase/migrations/20261204194610_enforce_historical_cash_materiality_at_posting.sql", "40c35a8fca112775c670103d965ca06c93feceb3"],
  ["../../supabase/migrations/20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql", "8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5"],
  ["../../supabase/migrations/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql", "89af45d083c8ab02fabac72734c47674b4fc2d2e"],
  ["../../supabase/migrations/20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql", "5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34"],
];

test("restored and duplicate-pair counterpart sources retain their reviewed Git blob identities", async () => {
  for (const [path, expected] of verifiedGitBlobs) {
    const content = await readFile(new URL(path, import.meta.url));
    const header = Buffer.concat([Buffer.from(`blob ${content.length}`), Buffer.from([0])]);
    const actual = createHash("sha1").update(Buffer.concat([header, content])).digest("hex");
    assert.equal(actual, expected, `Git blob provenance mismatch: ${path}`);
  }
});
