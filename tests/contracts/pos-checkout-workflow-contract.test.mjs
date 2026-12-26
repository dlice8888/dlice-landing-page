import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");

test("POS and Checkout acceptance is manual-only and Staging-only", () => {
  assert.match(workflow, /on:\s*\n\s+workflow_dispatch:/);
  const posJob = workflow.slice(workflow.indexOf("  cashier-pos-e6:"), workflow.indexOf("  owner-import:"));
  assert.ok(posJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(posJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(posJob.includes("inputs.confirm_staging_pos_mutations == true"));
  assert.match(workflow, /group: dlice-master-staging-acceptance-/);
  assert.match(workflow, /cancel-in-progress: \$\{\{ github.event_name == 'pull_request' \}\}/);
  assert.match(workflow, /permissions:\s*\n\s+contents: read/);
  assert.ok((workflow.match(/environment: staging/g) || []).length >= 2);
});

test("read-only Cashier access requires its own explicit boolean confirmation", () => {
  assert.match(workflow, /confirm_staging_access_verification:[\s\S]*?required: true[\s\S]*?type: boolean[\s\S]*?default: false/);
  assert.match(workflow, /cashier-access-verification:[\s\S]*?inputs\.confirm_staging_access_verification == true/);
  assert.match(workflow, /CONFIRM_STAGING_ACCESS_VERIFICATION: \$\{\{ inputs\.confirm_staging_access_verification \}\}/);
  assert.match(workflow, /tests\/staging\/cashier-access-positive\.mjs/);
  assert.match(workflow, /staging-cashier-access-evidence-/);
});

test("mutating Cashier POS E6 requires a separate explicit confirmation and exact Staging target", () => {
  assert.match(workflow, /confirm_staging_mutations:[\s\S]*?required: true[\s\S]*?type: boolean[\s\S]*?default: false/);
  assert.match(workflow, /cashier-pos-e6:[\s\S]*?inputs\.confirm_staging_pos_mutations == true/);
  assert.match(workflow, /CONFIRM_STAGING_MUTATIONS: \$\{\{ inputs\.confirm_staging_pos_mutations \}\}/);
  assert.match(workflow, /refs\/heads\/staging/);
  assert.match(workflow, /higoadrzxnhzbbwhdbmh\.supabase\.co/);
  assert.match(workflow, /set \+x/);
  assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /owner-cashier-access-attestation\.mjs/);
  assert.match(workflow, /kds-pos-stock-positive\.mjs/);
  assert.match(workflow, /kds-pos-stock-reconciliation\.json/);
  assert.match(workflow, /cash_reconciliation_id/);
  assert.match(workflow, /shift_close/);
});

test("both jobs use existing identities and never provision or grant users", () => {
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_CASHIER_USER_ID/);
  assert.match(workflow, /STAGING_SUPABASE_PUBLIC_KEY/);
  assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.doesNotMatch(workflow, /create user|grant membership|insert into public\.tenant_memberships/i);
});
