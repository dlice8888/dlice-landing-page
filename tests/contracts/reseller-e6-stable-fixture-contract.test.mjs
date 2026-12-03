import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const workflow = await readFile(new URL("../../.github/workflows/reseller-e6-staging.yml", import.meta.url), "utf8");
const runner = await readFile(new URL("../../scripts/qa/reseller-e6-staging.mjs", import.meta.url), "utf8");

test("Reseller E6 staging is manual-only and explicitly gated", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_staging_mutations/);
  assert.match(workflow, /vars\.RESELLER_E6_FIXTURE_PROVISIONING_READY\s*==\s*'true'/);
  assert.doesNotMatch(workflow, /pull_request:|push:|schedule:/);
  assert.match(workflow, /environment:\s*staging/);
});

test("Reseller E6 runner requires stable cashier and approver identities", () => {
  for (const role of ["CASHIER", "APPROVER"]) {
    assert.match(workflow, new RegExp("STAGING_RESELLER_E6_" + role + "_USER_ID"));
    assert.match(workflow, new RegExp("STAGING_RESELLER_E6_" + role + "_EMAIL"));
    assert.match(workflow, new RegExp("STAGING_RESELLER_E6_" + role + "_PASSWORD"));
    assert.match(runner, new RegExp("STAGING_RESELLER_E6_" + role + "_USER_ID"));
  }
  assert.match(runner, /session\.user\.id === userId/);
  assert.match(runner, /exactly one active tenant membership/);
  assert.match(runner, /permissions must be explicitly granted through the audited Owner workflow/);
  assert.match(runner, /exactly one active branch assignment/);
});

test("Reseller E6 runner cannot create per-run Auth identities", () => {
  assert.doesNotMatch(runner, /\/auth\/v1\/admin\/users/);
  assert.doesNotMatch(runner, /email_confirm:\s*true/);
  assert.doesNotMatch(runner, /qa_res_e6_\s*\+\s*kind\s*\+/);
  assert.match(runner, /refusing to create an identity/);
});
