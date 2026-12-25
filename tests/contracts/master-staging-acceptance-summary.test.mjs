import assert from "node:assert/strict";
import test from "node:test";
import { readFile } from "node:fs/promises";
import { buildAcceptanceSummary } from "../../scripts/staging/master-acceptance-summary.mjs";

const passing = {
  QUALITY: "success",
  POLICY: "success",
  TENANT: "success",
  MIGRATION: "success",
  E6: "success",
  CONFIRM_READ_ONLY: "true",
  CONFIRM_MUTATIONS: "true",
  CANDIDATE_SHA: "candidate-sha",
};

test("all five acceptance gates PASS only when every job actually succeeds", () => {
  const report = buildAcceptanceSummary(passing);
  assert.equal(report.status, "PASS");
  assert.ok(Object.values(report.gates).every((value) => value === "PASS"));
  assert.equal(report.candidate_sha, "candidate-sha");
  assert.equal(report.release_gates_opened, false);
  assert.equal(report.business_payloads_sent_by_orchestrator, false);
});

test("a required fail-closed skipped gate is BLOCKED, not FAIL or PASS", () => {
  const report = buildAcceptanceSummary({ ...passing, TENANT: "skipped", E6: "skipped" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.tenant_isolation_p01_p15, "BLOCKED");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
  assert.equal(report.blocked_reasons.tenant_isolation_p01_p15, "required_gate_not_executed");
});

test("a cancelled gate is BLOCKED and remains distinct from authorization failure", () => {
  const report = buildAcceptanceSummary({ ...passing, MIGRATION: "cancelled" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.migration_reconciliation, "BLOCKED");
  assert.equal(report.blocked_reasons.migration_reconciliation, "job_cancelled_before_acceptance");
});

test("an actual failed job remains FAIL even when dependent jobs are skipped", () => {
  const report = buildAcceptanceSummary({ ...passing, POLICY: "failure", TENANT: "skipped", MIGRATION: "skipped", E6: "skipped" });
  assert.equal(report.status, "FAIL");
  assert.equal(report.gates.mutation_policy, "FAIL");
  assert.equal(report.gates.tenant_isolation_p01_p15, "BLOCKED");
});

test("unconfirmed E6 is explicitly BLOCKED and never treated as a successful partial run", () => {
  const report = buildAcceptanceSummary({ ...passing, E6: "skipped", CONFIRM_MUTATIONS: "false" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
  assert.equal(report.blocked_reasons.authenticated_e6, "mutation_confirmation_not_provided");
});


test("master quality job is inlined and checks out the exact candidate SHA", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  assert.ok(workflow.includes("ref: ${{ github.sha }}"));
  assert.ok(workflow.includes("persist-credentials: false"));
  assert.ok(workflow.includes("node scripts/quality-checks.mjs"));
  assert.ok(!workflow.includes("uses: ./.github/workflows/reusable-node-contract.yml"));
});


test("all master child workflows expose workflow_call and preserve their input contracts", async () => {
  const master = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  const childPaths = [...master.matchAll(/uses:\s*\.\/.github\/workflows\/([^\s]+\.yml)/g)].map((match) => match[1]);
  assert.equal(childPaths.length, 3, "expected exactly three remaining protected child workflows after inlining mutation policy");
  assert.ok(!master.includes("staging-mutation-policy-audit.yml"), "mutation policy must be inlined in the master orchestrator");
  assert.match(master, /node scripts\/staging\/mutation-policy-audit\.mjs/);
  const policyScript = await readFile(new URL("../../scripts/staging/mutation-policy-audit.mjs", import.meta.url), "utf8");
  assert.ok(policyScript.includes("staging-kds-pos-stock-positive-e2e.yml"));
  assert.ok(policyScript.includes("staging-procurement-positive-e2e.yml"));
  assert.ok(policyScript.includes("confirm_staging_mutations"));
  for (const childPath of childPaths) {
    const child = await readFile(new URL("../../.github/workflows/" + childPath, import.meta.url), "utf8");
    assert.match(child, /^on:\s*\r?\n[\s\S]*?^  workflow_call:/m, childPath + " must declare workflow_call");
  }
  const migration = await readFile(new URL("../../.github/workflows/staging-migration-reconciliation.yml", import.meta.url), "utf8");
  assert.match(migration, /source_count.*182|source_count/);
  assert.match(migration, /== "182"/);
  for (const name of [
    "20261222144721_dlc_hq_shared_daily_sku_capacity.sql",
    "20261223160000_reseller_payment_lifecycle_settlement_finance.sql",
    "20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql",
  ]) assert.ok(migration.includes(name), "migration contract missing " + name);
  const hr = await readFile(new URL("../../.github/workflows/staging-hr-onboarding-e2e.yml", import.meta.url), "utf8");
  assert.match(hr, /workflow_call:[\s\S]*?confirm_staging_mutations:[\s\S]*?required: true[\s\S]*?type: boolean/);
});
