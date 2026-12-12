import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
const migration = await readFile(new URL("../../supabase/migrations/20261213100000_canonical_tenant_display_names.sql", import.meta.url), "utf8");
test("canonical tenant display names are explicit and role-neutral", () => {
  for (const name of ["D’Lice Internal", "D’Lice QA Isolation", "D’Lice Reseller"]) assert.ok(migration.includes(name));
  assert.match(migration, /slug = 'dlice-default'/);
  assert.match(migration, /slug = 'staging-isolation'/);
  assert.match(migration, /slug = 'staging-reseller'/);
  assert.match(migration, /account_type = 'reseller'/);
  assert.match(migration, /status = 'trial'/);
});
test("QA isolation remains distinct from reseller", () => {
  assert.match(migration, /staging-isolation/);
  assert.match(migration, /staging-reseller/);
  assert.match(migration, /not merged into the reseller tenant/i);
});
test("display-name migration preserves immutable identities", () => {
  assert.match(migration, /legal_name = 'D’Lice Internal'/);
  assert.match(migration, /name = 'QA Isolation Branch'/);
  assert.match(migration, /name = 'QA Reseller Branch'/);
  assert.doesNotMatch(migration, /SET\s+id\s*=|DELETE\s+FROM|TRUNCATE\s+/i);
  assert.match(migration, /CANONICAL_INTERNAL_TENANT_NOT_UNIQUE/);
});
