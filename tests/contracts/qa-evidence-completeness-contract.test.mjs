import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const concurrency = await readFile(
  new URL("../../scripts/qa/150-branch-concurrency.sh", import.meta.url),
  "utf8",
);
const restore = await readFile(
  new URL("../../scripts/qa/backup-restore-drill.sh", import.meta.url),
  "utf8",
);

test("150-branch isolation evidence records failed transactions, sample counts and latency", () => {
  for (const key of [
    "tenant_a_failed_transactions",
    "tenant_a_transaction_samples",
    "tenant_a_p95_latency_ms",
    "tenant_a_p99_latency_ms",
    "tenant_b_failed_transactions",
    "tenant_b_transaction_samples",
    "tenant_b_p95_latency_ms",
    "tenant_b_p99_latency_ms",
    "total_drill_duration_ms",
  ]) assert.ok(concurrency.includes(key), "missing concurrency evidence field: " + key);
  assert.match(concurrency, /managed_application_performance_certification[^\\n]*false/);
  assert.match(concurrency, /LOAD_ASSERT_FAILED/);
});

test("backup/restore evidence records both sides of every checksum and row-count assertion", () => {
  for (const key of [
    "expected_data_checksum_md5",
    "restored_data_checksum_md5",
    "expected_branches",
    "restored_branches",
    "expected_events",
    "restored_events",
    "tenant_a_visible_branches",
    "tenant_a_visible_events",
    "tenant_b_visible_branches",
    "tenant_b_visible_events",
    "cross_tenant_event_rows_visible",
    "pre_snapshot_committed_rows_lost",
    "post_snapshot_intentional_rows_not_restored",
    "restored_rls_tables",
    "restore_drill_rto_ms",
  ]) assert.ok(restore.includes(key), "missing backup/restore evidence field: " + key);
  assert.match(restore, /managed_backup_certification[^\\n]*false/);
  assert.match(restore, /assert_eq/);
});
