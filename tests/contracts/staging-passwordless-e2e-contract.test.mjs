import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
const root = new URL("../../", import.meta.url);
const [kw,pw,ks,ps,auth,tw] = await Promise.all([
  ".github/workflows/staging-kds-pos-stock-positive-e2e.yml",
  ".github/workflows/staging-procurement-positive-e2e.yml",
  "tests/staging/kds-pos-stock-positive.mjs",
  "tests/staging/procurement-receiving-positive.mjs",
  "tests/runtime/staging-passwordless-auth.mjs",
  ".github/workflows/staging-tenant-isolation-acceptance.yml",
].map(p => readFile(new URL(p, root), "utf8")));

test("positive staging workflows remain manual, staging-only, and explicitly confirmed", () => {
  for (const x of [kw,pw]) {
    assert.match(x,/workflow_dispatch:/);
    assert.match(x,/confirm_staging_mutations:/);
    assert.match(x,/environment: staging/);
    assert.match(x,/refs\/heads\/staging/);
    assert.match(x,/STAGING_SUPABASE_SERVICE_ROLE_KEY:/);
    assert.doesNotMatch(x,/STAGING_TEST_OWNER_(?:USERNAME|PASSWORD)/);
  }
});
test("positive E2E uses existing Auth identities via one-time magic links", () => {
  for (const x of [ks,ps]) {
    assert.match(x,/tokenForExistingUser/);
    assert.match(x,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
    assert.doesNotMatch(x,/grant_type=password/);
  }
  assert.match(ps,/STAGING_BRANCH_MANAGER_USER_ID/);
  assert.doesNotMatch(ps,/STAGING_TENANT_[AB]_USER_ID/);
  assert.match(pw,/STAGING_BRANCH_MANAGER_USER_ID/);
});
test("Finance and Branch Manager are distinct workflow identities", () => {
  assert.match(ps,/STAGING_FINANCE_USER_ID/);
  assert.match(pw,/STAGING_FINANCE_USER_ID/);
});
test("passwordless helper never creates or mutates Auth users", () => {
  assert.match(auth,/auth\/v1\/admin\/generate_link/);
  assert.match(auth,/auth\/v1\/verify/);
  assert.match(auth,/auth\/v1\/logout\?scope=local/);
  assert.doesNotMatch(auth,/createUser|updateUserById|password:/);
});
test("P01-P09 tenant isolation workflow is manual, trusted-staging-only, and uses OIDC", () => {
  assert.doesNotMatch(tw,/^  push:/m);
  assert.doesNotMatch(tw,/^  pull_request:/m);
  assert.match(tw,/workflow_dispatch:/);
  assert.match(tw,/id-token: write/);
  assert.match(tw,/if: github\.ref == 'refs\/heads\/staging'/);
  assert.match(tw,/staging-tenant-session/);
  assert.doesNotMatch(tw,/refs\/heads\/chore\/staging-role-account-identifiers/);
  assert.doesNotMatch(tw,/STAGING_SUPABASE_SERVICE_ROLE_KEY|USERNAME|PASSWORD/);
});
