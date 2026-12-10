import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  new URL("../../supabase/migrations/20261210132610_branch_manager_remove_finance_permission.sql", import.meta.url),
  "utf8",
);

test("Branch Manager job-description baseline cannot grant Finance", () => {
  assert.match(migration, /where code = 'branch_manager'/);
  assert.match(migration, /default_permissions[^;]*- 'finance'/s);
  assert.match(migration, /Branch Manager must not retain Finance permission/);
  assert.doesNotMatch(migration, /grant\s+finance/i);
});
