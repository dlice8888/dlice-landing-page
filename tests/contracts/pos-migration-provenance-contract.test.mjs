import test from "node:test";
import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";

const migrationDir = new URL("../../supabase/migrations/", import.meta.url);
const archiveDir = new URL("../../docs/migration-source-archive/20261130/", import.meta.url);
const disposition = await readFile(new URL("POS_MIGRATION_SOURCE_DISPOSITION_20261228.md", archiveDir), "utf8");
const active = await readdir(migrationDir);
const archive = await readdir(archiveDir);
const activeVersions = new Set(active.filter((name) => name.endsWith(".sql")).map((name) => name.slice(0, 14)));

test("DLC-HQ shared capacity and current four source-only migrations remain canonical", () => {
  for (const version of ["20261222144721", "20261129170000", "20261223160000", "20261224120000", "20261227162100"]) {
    assert.ok(activeVersions.has(version), "missing canonical migration " + version);
  }
});

test("superseded POS candidates remain archived and are not executable migration sources", () => {
  for (const version of ["20261129180000", "20261130121101", "20261130121102", "20261130121103"]) {
    assert.ok(!activeVersions.has(version), "historical candidate must not be active: " + version);
  }
  for (const name of [
    "20261129180000_pos_atomic_receipt_persistence.sql",
    "20261130121101_pos_hq_manual_payment_cross_tenant.sql",
    "20261130121102_harden_owner_branch_assignment_json_boolean.sql",
    "20261130121103_pos_cash_tender_single_atomic_finalize.sql",
  ]) assert.ok(archive.includes(name), "missing archived source " + name);
});

test("migration disposition preserves exact source/remote evidence and fail-closed boundaries", () => {
  for (const value of [
    "184 unique source migration versions",
    "180 remote applied versions",
    "zero remote-only versions",
    "20261129170000",
    "20261223160000",
    "20261224120000",
    "20261227162100",
    "No hosted migration apply",
    "Production change",
  ]) assert.ok(disposition.includes(value), "missing disposition evidence: " + value);
});
