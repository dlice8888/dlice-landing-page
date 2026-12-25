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
