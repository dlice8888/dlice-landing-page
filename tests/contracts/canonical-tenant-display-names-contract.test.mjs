import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const migration = await readFile(
  new URL("../../supabase/migrations/20261212192430_canonical_tenant_display_names.sql", import.meta.url),
  "utf8",
);
const crosswalk = await readFile(
  new URL("../../docs/audit/ROLE_BASED_NAMING_CROSSWALK_20261213.md", import.meta.url),
  "utf8",
);

test("canonical tenant display names are explicit and role-neutral", () => {
  for (const name of ["D’Lice Internal", "D’Lice QA Isolation", "D’Lice Reseller"]) {
    assert.ok(migration.includes(name));
  }
  assert.match(migration, /slug\s*=\s*'dlice-default'/);
  assert.match(migration, /slug\s*=\s*'staging-isolation'/);
  assert.match(migration, /slug\s*=\s*'staging-reseller'/);
  assert.match(migration, /account_type\s*=\s*'reseller'/);
  assert.match(migration, /status\s*=\s*'trial'/);
});

test("QA isolation remains distinct from the reseller tenant", () => {
  assert.match(crosswalk, /staging-isolation/);
  assert.match(crosswalk, /staging-reseller/);
  assert.match(crosswalk, /it is not Reseller/i);
  assert.match(crosswalk, /not D’Lice Reseller/i);
});

test("display-name migration preserves immutable identities", () => {
  assert.match(migration, /legal_name\s*=\s*'D’Lice Internal'/);
  assert.match(migration, /name\s*=\s*'QA Isolation Branch'/);
  assert.match(migration, /name\s*=\s*'QA Reseller Branch'/);
  assert.doesNotMatch(migration, /SET\s+id\s*=|DELETE\s+FROM|TRUNCATE\s+/i);
  assert.match(migration, /CANONICAL_INTERNAL_TENANT_NOT_UNIQUE/);
});
