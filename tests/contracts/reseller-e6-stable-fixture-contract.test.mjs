import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const runner = await readFile(new URL("../../scripts/qa/reseller-e6-staging.mjs", import.meta.url), "utf8");

test("Reseller E6 staging is manual-only and explicitly gated", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_reseller_e6_mutations/);
  assert.match(workflow, /vars\.RESELLER_E6_FIXTURE_PROVISIONING_READY\s*==\s*'true'/);
  assert.match(workflow, /authenticated-reseller-e6:[\s\S]*?github.event_name == 'workflow_dispatch'/);
  assert.match(workflow, /environment:\s*staging/);
});

test("Reseller E6 runner requires role-based Owner, Reseller, Cashier and Finance identities", () => {
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_RESELLER_USER_ID/);
  assert.match(runner, /STAGING_OWNER_USER_ID/);
  assert.match(runner, /STAGING_RESELLER_USER_ID/);
  assert.match(runner, /verifyResellerChannelAccess/);
  assert.match(runner, /erp-list-reseller-order-catalog/);
  assert.match(runner, /erp-list-reseller-sales-orders/);
  assert.match(runner, /tokenForExistingUser/);
  assert.match(runner, /revokeLocalSession/);
  for (const role of ["CASHIER", "FINANCE"]) {
    assert.match(workflow, new RegExp("STAGING_" + role + "_USER_ID"));
    assert.match(workflow, new RegExp("STAGING_" + role + "_EMAIL"));
    assert.match(workflow, new RegExp("STAGING_" + role + "_PASSWORD"));
    assert.match(runner, /prefix \+ "_USER_ID"/);
  }
  assert.match(runner, /session\.user\.id === userId/);
  assert.match(runner, /exactly one active tenant membership/);
  assert.match(runner, /dlice_save_branch_assignment_audited/);
  assert.match(runner, /dlice_set_tenant_cashier_access_atomic/);
  assert.match(runner, /dlice_set_tenant_member_permissions_audited/);
  assert.match(runner, /p_permissions:\s*\["finance"\]/);
  assert.match(runner, /Approver must receive Finance-only permission/);
  assert.match(runner, /unexpected tenant permissions/);
  assert.match(runner, /unexpected active position/);
  assert.match(runner, /Cashier membership must be POS-only/);
  assert.match(runner, /Approver membership must be Finance-only/);
  assert.match(runner, /exactly one active branch assignment/);
  assert.match(runner, /erp-create-settlement/);
  assert.match(runner, /erp-match-settlement/);
  assert.match(runner, /erp-reconcile-cash-drawer/);
  assert.match(runner, /erp-close-shift/);
  assert.doesNotMatch(runner, /rest\("payment_settlements"/);
  assert(runner.indexOf("await prepareApproverAccess();") < runner.indexOf("await prepareCashierAccess();"),
    "Approver Finance preflight must pass before any Cashier fixture mutation.");
});

test("Reseller E6 runner cannot create per-run Auth identities", () => {
  assert.doesNotMatch(runner, /\/auth\/v1\/admin\/users/);
  assert.doesNotMatch(runner, /email_confirm:\s*true/);
  assert.doesNotMatch(runner, /qa_res_e6_\s*\+\s*kind\s*\+/);
  assert.match(runner, /refusing to create an identity/);
});
