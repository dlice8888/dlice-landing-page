import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const migration = await readFile(new URL("../../supabase/migrations/20261210172847_retire_legacy_staging_tenant_branch_labels.sql", import.meta.url), "utf8");

test("already-applied staging label migration is tracked under its exact remote version", () => {
  for (const oldLabel of ["dlice-qa-isolation-b","QA-TENANT-B","qa-reseller-e6-20261130","QA-RESELLER-E6","QA-DLICE-A","QA-DLICE-B","QA-DLICE-C"]) {
    assert.ok(migration.includes(oldLabel), `Migration must explicitly retire ${oldLabel}`);
  }
  for (const newLabel of ["staging-isolation","STAGING-ISOLATION-01","staging-reseller","STAGING-RESELLER-01","STAGING-OPS-01","STAGING-OPS-02","STAGING-OPS-03"]) {
    assert.ok(migration.includes(newLabel), `Migration must use canonical label ${newLabel}`);
  }
  assert.match(migration, /Cannot rename/);
  assert.match(migration, /preserving tenant UUIDs, branch UUIDs/);
  assert.doesNotMatch(migration, /DELETE\s+FROM|UPDATE\s+public\.tenants\s+SET\s+id\s*=|UPDATE\s+public\.branches\s+SET\s+id\s*=/i);
});
