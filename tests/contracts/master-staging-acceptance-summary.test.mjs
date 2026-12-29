import assert from "node:assert/strict";
import test from "node:test";
import { readFile } from "node:fs/promises";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { buildAcceptanceSummary, extractFirstErrorLine, parseUiValidationReport, parseMigrationProvenanceManifest, parseTenantIsolationEvidence, parseCrossModuleEvidence } from "../../scripts/staging/master-acceptance-summary.mjs";

const passing = {
  QUALITY: "success",
  POLICY: "success",
  BACKUP: "success",
  BACKUP_EXECUTED: "true",
  BRANCH_CONCURRENCY: "success",
  BRANCH_CONCURRENCY_EXECUTED: "true",
  PUBLIC_P0: "success",
  BROWSER_SMOKE: "success",
  CORS: "success",
  WORKFLOW: "success",
  WORKFLOW_COMPLETE: "true",
  TENANT: "success",
  CROSS_MODULE: "success",
  MIGRATION: "success",
  MIGRATION_E6_READY: "true",
  E6: "success",
  CONFIRM_READ_ONLY: "true",
  CONFIRM_MUTATIONS: "true",
  CANDIDATE_SHA: "candidate-sha",
};

test("all acceptance gates PASS only when every job actually succeeds", () => {
  const report = buildAcceptanceSummary(passing, [], [], null, null,
    {status:"PASS",required:15,executed:15,pass:15,fail:0,blocked:0},
    {status:"PASS",probe_count:1,counts:{pass:1,fail:0,blocked:0}});
  assert.equal(report.status, "BLOCKED", "all CI gates passing cannot certify domains whose business-layer evidence did not run");
  assert.ok(Object.values(report.gates).every((value) => value === "PASS"));
  assert.ok(report.domains.every((domain) => domain.status !== "PASS"));
  assert.equal(report.candidate_sha, "candidate-sha");
  assert.equal(report.release_gates_opened, false);
  assert.equal(report.business_payloads_sent_by_orchestrator, false);
});

test("read-only reconciliation with four or five exact pending hosted migrations is BLOCKED for E6, not FAIL", () => {
  const report = buildAcceptanceSummary({
    ...passing,
    MIGRATION_E6_READY: "false",
    E6: "skipped",
  });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.migration_reconciliation, "BLOCKED");
  assert.equal(report.blocked_reasons.migration_reconciliation, "hosted_migrations_pending_operator_approval");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
});

test("P01-P15 PASS remains distinct when cross-module write probes are safely blocked by closed release gates", () => {
  const report = buildAcceptanceSummary({
    ...passing,
    CROSS_MODULE: "blocked",
    E6: "skipped",
    CONFIRM_MUTATIONS: "false",
  }, [], [], null, null,
    {status:"PASS",required:15,executed:15,pass:15,fail:0,blocked:0},
    {status:"BLOCKED",probe_count:2,counts:{pass:0,fail:0,blocked:2}});
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.tenant_isolation_p01_p15, "PASS");
  assert.equal(report.gates.cross_module_write_boundaries, "BLOCKED");
  assert.equal(report.blocked_reasons.cross_module_write_boundaries, "cross_module_probes_blocked_or_not_authorization_evaluated");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
});
test("P0 public, browser and CORS checks are mandatory before Staging E6", () => {
  const report = buildAcceptanceSummary({ ...passing, PUBLIC_P0: "skipped", E6: "skipped" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.public_p0, "BLOCKED");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
});

test("backup/restore and branch-concurrency preflights are mandatory before Staging E6", () => {
  const report = buildAcceptanceSummary({ ...passing, BACKUP: "skipped", E6: "skipped" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.backup_restore_preflight, "BLOCKED");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
});

test("wrapper job success with skipped backup or concurrency steps is BLOCKED, not PASS", () => {
  const report = buildAcceptanceSummary({
    ...passing,
    BACKUP_EXECUTED: "false",
    BRANCH_CONCURRENCY_EXECUTED: "false",
    E6: "skipped",
  });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.backup_restore_preflight, "BLOCKED");
  assert.equal(report.blocked_reasons.backup_restore_preflight, "backup_restore_step_not_executed");
  assert.equal(report.gates.branch_concurrency_preflight, "BLOCKED");
  assert.equal(report.blocked_reasons.branch_concurrency_preflight, "branch_concurrency_step_not_executed");
});

test("a non-consolidated workflow inventory is BLOCKED and cannot authorize E6", () => {
  const report = buildAcceptanceSummary({ ...passing, WORKFLOW: "success", WORKFLOW_COMPLETE: "false", E6: "skipped" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.workflow_consolidation, "BLOCKED");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
});

test("a required fail-closed skipped gate is BLOCKED, not FAIL or PASS", () => {
  const report = buildAcceptanceSummary({ ...passing, TENANT: "skipped", E6: "skipped" });
  assert.equal(report.status, "BLOCKED");
  assert.equal(report.gates.tenant_isolation_p01_p15, "BLOCKED");
  assert.equal(report.gates.authenticated_e6, "BLOCKED");
  assert.equal(report.blocked_reasons.tenant_isolation_p01_p15, "tenant_isolation_subsuite_artifact_missing");
});

test("cross-module probes skipped with the parent tenant workflow are classified as not dispatched", () => {
  const report = buildAcceptanceSummary({ ...passing, TENANT: "skipped", CROSS_MODULE: "", E6: "skipped" });
  assert.equal(report.gates.cross_module_write_boundaries, "BLOCKED");
  assert.equal(report.blocked_reasons.cross_module_write_boundaries, "tenant_isolation_workflow_not_dispatched_on_this_event");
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


test("new PR commits supersede stale PR checks but never cancel protected Staging runs", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  assert.ok(workflow.includes("group: dlice-master-staging-acceptance-\${{ github.ref }}-\${{ github.event_name }}"));
  assert.ok(workflow.includes("cancel-in-progress: \${{ github.event_name == 'pull_request' }}"));
  assert.ok(workflow.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(workflow.includes("github.event_name == 'workflow_dispatch'"));
});

test("master preserves push and pull-request quality triggers through a composite action", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  const suite = await readFile(new URL("../../.github/actions/quality-suite/action.yml", import.meta.url), "utf8");
  assert.match(workflow, /^  push:/m);
  assert.match(workflow, /^  pull_request:/m);
  assert.ok(workflow.includes("uses: ./.github/actions/quality-suite"));
  assert.match(suite, /using: composite/);
  assert.ok(suite.includes("node --test tests/contracts/*.test.mjs"));
  assert.ok(suite.includes("deno test supabase/functions/dlice-orders/tenant-permissions_test.ts"));
  const lines = suite.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    if (/^\s{6}run:/.test(lines[i])) {
      let start = i - 1;
      while (start >= 0 && !/^\s{4}-\s+name:/.test(lines[start])) start--;
      const shells = lines.slice(start, i).filter((line) => /^\s{6}shell:/.test(line));
      assert.equal(shells.length, 1, "every composite run step must have exactly one shell declaration");
    }
  }
});

test("disposable PostgreSQL drills are inlined with isolated services and original trigger filters", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  const runner = await readFile(new URL("../../.github/actions/postgres-qa-script/action.yml", import.meta.url), "utf8");
  assert.ok(workflow.includes("backup-restore:"));
  assert.ok(workflow.includes("branch-concurrency:"));
  assert.ok(workflow.includes("scripts/qa/backup-restore-drill.sh"));
  assert.ok(workflow.includes("scripts/qa/150-branch-concurrency.sh"));
  assert.ok(workflow.includes("uses: ./.github/actions/postgres-qa-script"));
  assert.ok(workflow.includes("qa/backup-restore-drill-20261125"));
  assert.ok(workflow.includes("qa/150-branch-concurrency-20261125"));
  assert.match(runner, /postgres:17\.11/);
  assert.match(runner, /docker run --rm --network host/);
});

test("disposable PostgreSQL drills retain machine-readable checksummed evidence", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  const backup = await readFile(new URL("../../scripts/qa/backup-restore-drill.sh", import.meta.url), "utf8");
  const load = await readFile(new URL("../../scripts/qa/150-branch-concurrency.sh", import.meta.url), "utf8");
  assert.ok(workflow.includes("backup-restore-drill-evidence-"));
  assert.ok(workflow.includes("150-branch-concurrency-evidence-"));
  assert.ok(workflow.includes("actions/upload-artifact@"));
  assert.ok(backup.includes("backup_sha256"));
  assert.ok(backup.includes("backup-restore-drill-evidence.json.sha256"));
  assert.ok(backup.includes("restored_data_checksum_md5"));
  assert.ok(backup.includes("pre_snapshot_committed_rows_lost"));
  assert.ok(load.includes("tenant_a_p95_latency_ms"));
  assert.ok(load.includes("tenant_b_p99_latency_ms"));
  assert.ok(load.includes("EVIDENCE_SHA256"));
  assert.ok(load.includes("150-branch-concurrency-evidence.json.sha256"));
});

test("reusable Node contract workflow is replaced by a master-owned composite action", async () => {
  const action = await readFile(new URL("../../.github/actions/node-contract/action.yml", import.meta.url), "utf8");
  const master = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  assert.match(action, /using: composite/);
  assert.match(action, /actions\/setup-node@v4/);
  assert.match(action, /run: \${{ inputs.test_command }}/);
  for (const job of [
    "owner-command-center-contract:",
    "feature-evidence-acceptance:",
    "midtrans-provider-contracts:",
    "internal-table-deny-policy-contract:",
    "procurement-requisition-contract:",
    "procurement-receiving-contract:",
    "kitchen-kds-offline-contract:",
    "rest-deny:",
  ]) assert.ok(master.includes(job), job);
  assert.ok(master.includes("uses: ./.github/actions/node-contract"));
  assert.ok(!master.includes("uses: ./.github/workflows/reusable-node-contract.yml"));
});

test("master consolidates Owner, Midtrans, internal-table, Procurement, Kitchen and REST contract jobs", async () => {
  const master = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  for (const job of [
    "owner-command-center-contract:",
    "legacy-contract-path-filter:",
    "owner-command-center-runtime:",
    "feature-evidence-acceptance:",
    "midtrans-provider-contracts:",
    "internal-table-deny-policy-contract:",
    "procurement-requisition-contract:",
    "procurement-receiving-contract:",
    "procurement-contract:",
    "procurement-positive-e2e:",
    "cashier-access-verification:",
    "cashier-pos-e6:",
    "qa-finance-controller-provisioning:",
    "staging-it-identity-provisioning:",
    "owner-auth-repair:",
    "e6-fixture-cleanup:",
    "branch-operations-disposable-replay:",
    "crm-disposable-replay:",
    "stock-transfer-tenant-boundary:",
    "disposable-migration-replay:",
    "kitchen-kds-offline-contract:",
    "rest-deny:",
  ]) assert.ok(master.includes(job), job);
  assert.ok(!master.includes("uses: ./.github/workflows/"));
  assert.match(master, /needs\.legacy-contract-path-filter\.outputs\.owner_runtime == 'true'/);
  assert.match(master, /github\.ref == 'refs\/heads\/staging'/);
  assert.ok(master.includes("STAGING_SUPABASE_SERVICE_ROLE_KEY: \${{ secrets.STAGING_SUPABASE_SERVICE_ROLE_KEY }}"));
});

test("E6 fixture cleanup is opt-in, post-E6, and deletion remains fail-closed", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  const cleanupScript = readFileSync("scripts/qa/e6-fixture-cleanup.py", "utf8");
  assert.match(master, /confirm_e6_fixture_cleanup:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  assert.ok(master.includes("DELETE-72-E6-STAGING"));
  const start = master.indexOf("  e6-fixture-cleanup:");
  const end = master.indexOf("  acceptance-summary:", start);
  const job = master.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.ok(job.includes("inputs.confirm_e6_fixture_cleanup == true"));
  assert.ok(job.includes("needs.authenticated-e6.result == 'success'"));
  assert.ok(job.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(job.includes("e6-fixture-cleanup.py"));
  assert.ok(cleanupScript.includes("Auth deletion is intentionally disabled"));
  assert.ok(cleanupScript.indexOf("Auth deletion is intentionally disabled") < cleanupScript.indexOf("requests.delete("));
});

test("Owner Auth metadata repair is a separate explicit Staging-only mutation", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  assert.match(master, /confirm_owner_auth_repair:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  const start = master.indexOf("  owner-auth-repair:");
  const end = master.indexOf("  acceptance-summary:", start);
  const job = master.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.ok(job.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(job.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(job.includes("inputs.confirm_owner_auth_repair == true"));
  assert.ok(job.includes("inputs.owner_auth_repair_user_id != ''"));
  assert.ok(job.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(job.includes("environment: staging"));
  assert.ok(job.includes("set-staging-platform-owner.mjs"));
});

test("STAGING_IT identity provisioning is manual, explicit and protected", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  assert.match(master, /confirm_create_it_identity:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  const start = master.indexOf("  staging-it-identity-provisioning:");
  const end = master.indexOf("  acceptance-summary:", start);
  const job = master.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.ok(job.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(job.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(job.includes("inputs.confirm_create_it_identity == true"));
  assert.ok(job.includes("inputs.identity_email != ''"));
  assert.ok(job.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(job.includes("needs.migration-reconciliation.outputs.e6_ready == 'true'"));
  assert.ok(job.includes("environment: staging"));
  assert.ok(job.includes("provision-it-auth-only.mjs"));
});

test("QA Finance Controller provisioning is a separate false-by-default Staging mutation lane", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  assert.match(master, /confirm_qa_finance_controller_provisioning:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  const start = master.indexOf("  qa-finance-controller-provisioning:");
  const end = master.indexOf("  acceptance-summary:", start);
  const job = master.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.ok(job.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(job.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(job.includes("inputs.confirm_qa_finance_controller_provisioning == true"));
  assert.ok(job.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(job.includes("needs.migration-reconciliation.outputs.e6_ready == 'true'"));
  assert.ok(job.includes("environment: staging"));
  assert.ok(job.includes("tests/staging/provision-qa-finance-controller.mjs"));
});

test("full migration replay is isolated to disposable local Supabase and has no hosted credentials", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  const script = readFileSync("scripts/qa/disposable-migration-replay.sh", "utf8");
  const start = master.indexOf("  disposable-migration-replay:");
  const end = master.indexOf("  acceptance-summary:", start);
  const job = master.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.ok(job.includes("needs: legacy-contract-path-filter"));
  assert.ok(job.includes("supabase/setup-cli@v1"));
  assert.ok(job.includes("version: 2.122.0"));
  assert.ok(job.includes("bash -n scripts/qa/disposable-migration-replay.sh"));
  assert.ok(job.includes("bash scripts/qa/disposable-migration-replay.sh"));
  assert.ok(!job.includes("STAGING_SUPABASE_SERVICE_ROLE_KEY"));
  assert.ok(script.includes("supabase start"));
  assert.ok(script.includes("supabase db reset"));
  assert.ok(script.includes("supabase test db"));
  assert.ok(!script.includes("supabase link --project-ref"));
  assert.ok(!script.includes("SUPABASE_ACCESS_TOKEN"));
});

test("Branch Operations, CRM and stock-transfer replays are disposable and credential-free", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  const branchOps = master.slice(master.indexOf("  branch-operations-disposable-replay:"), master.indexOf("  crm-disposable-replay:"));
  const crm = master.slice(master.indexOf("  crm-disposable-replay:"), master.indexOf("  stock-transfer-tenant-boundary:"));
  const stock = master.slice(master.indexOf("  stock-transfer-tenant-boundary:"), master.indexOf("  acceptance-summary:"));
  assert.ok(branchOps.includes("supabase start --exclude inbucket"));
  assert.ok(branchOps.includes("supabase db reset"));
  assert.ok(branchOps.includes("supabase test db"));
  assert.ok(crm.includes("supabase start --exclude inbucket"));
  assert.ok(crm.includes("supabase db reset --no-seed"));
  assert.ok(crm.includes("supabase test db"));
  assert.ok(stock.includes("services:"));
  assert.ok(stock.includes("postgres:17"));
  assert.ok(stock.includes("stock-transfer-tenant-boundary-20261120.sql"));
  for (const job of [branchOps, crm, stock]) {
    assert.ok(!job.includes("STAGING_SUPABASE_SERVICE_ROLE_KEY"));
    assert.ok(job.includes("needs: legacy-contract-path-filter"));
  }
});

test("P0 public, browser and runtime CORS probes are consolidated with exact Staging origin gates", () => {
  const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
  for (const job of ["public-p0:", "browser-smoke:", "cors-probes:"]) assert.ok(master.includes(job));
  assert.ok(master.includes("preview_url:"));
  assert.ok(master.includes("https://dlice-landing-page-git-staging-dlice8888-7332.vercel.app"));
  assert.ok(master.includes("P0_PUBLIC_ONLY:"));
  assert.ok(master.includes("VERCEL_AUTOMATION_BYPASS_SECRET: \${{ secrets.VERCEL_AUTOMATION_BYPASS_SECRET }}"));
  assert.ok(master.includes("https://cors-probe-foreign.invalid"));
  assert.ok(master.includes("ALLOWED_PREVIEW_ORIGIN"));
  assert.ok(master.includes("STAGING_EDGE_FUNCTION_URL"));
});

test("master quality job is inlined and checks out the exact candidate SHA", async () => {

  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  assert.ok(workflow.includes("run-name: D'Lice Master Acceptance • ${{ github.ref_name }} • ${{ github.event.pull_request.head.sha || github.sha }}"));
  assert.ok(workflow.includes("ref: ${{ github.event.pull_request.head.sha || github.sha }}"));
  assert.ok(workflow.includes("persist-credentials: false"));
  assert.ok(workflow.includes("uses: ./.github/actions/quality-suite"));
  const qualitySuite = await readFile(new URL("../../.github/actions/quality-suite/action.yml", import.meta.url), "utf8");
  assert.ok(qualitySuite.includes("node scripts/quality-checks.mjs"));
  assert.ok(!workflow.includes("uses: ./.github/workflows/reusable-node-contract.yml"));
});


test("master workflow is standalone and preserves the inlined acceptance contracts", async () => {
  const master = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  const childPaths = [...master.matchAll(/uses:\s*\.\/.github\/workflows\/([^\s]+\.yml)/g)].map((match) => match[1]);
  assert.equal(childPaths.length, 0, "the master workflow must be standalone with no reusable child workflow YAML");
  assert.ok(!master.includes("staging-tenant-isolation-acceptance.yml"), "P01-P15 must be inlined in master");
  assert.match(master, /environment: staging/);
  assert.match(master, /node tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
  assert.match(master, /node tests\/runtime\/dlice-cross-module-negative-acceptance\.mjs/);
  assert.ok(!master.includes("staging-mutation-policy-audit.yml"), "mutation policy must be inlined in the master orchestrator");
  assert.match(master, /node scripts\/staging\/mutation-policy-audit\.mjs/);
  const policyScript = await readFile(new URL("../../scripts/staging/mutation-policy-audit.mjs", import.meta.url), "utf8");
  assert.match(policyScript, /\["cashier-pos-e6", "confirm_staging_pos_mutations"\]/);
  assert.match(policyScript, /\["procurement-positive-e2e", "confirm_staging_procurement_mutations"\]/);
  assert.ok(master.includes("cashier-pos-e6:"));
  assert.ok(master.includes("procurement-positive-e2e:"));
  assert.ok(policyScript.includes("confirm_staging_mutations"));
  assert.match(master, /^  push:/m);
  const masterLines = master.split("\n");
  const hrStart = masterLines.findIndex((line) => line === "  authenticated-e6:");
  let hrEnd = hrStart + 1;
  while (hrEnd < masterLines.length && !/^  [A-Za-z0-9_-]+:\s*$/.test(masterLines[hrEnd])) hrEnd += 1;
  assert.ok(hrStart >= 0 && hrEnd > hrStart, "authenticated-e6 job must exist");
  const hrJob = masterLines.slice(hrStart, hrEnd).join("\n");
  assert.ok(hrJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(hrJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(hrJob.includes("inputs.confirm_staging_mutations == true"));
  assert.ok(!hrJob.includes("refs/heads/chore/"));
  assert.ok(!hrJob.includes("head_commit.message"));
  assert.ok(!hrJob.includes("[run-hr-onboarding-e2e]"));
  assert.ok(!hrJob.includes("[confirm_staging_mutations=true]"));
  assert.match(master, /node tests\/staging\/hr-onboarding-positive\.mjs/);
  assert.match(master, /node tests\/staging\/kds-pos-stock-positive\.mjs/);
  assert.match(master, /needs\.migration-reconciliation\.outputs\.e6_ready == 'true'/);
  assert.ok(master.includes("needs.workflow-consolidation.result == 'success'"));
  assert.ok(master.includes("needs.backup-restore.result == 'success'"));
  assert.ok(master.includes("needs.public-p0.result == 'success'"));
  assert.ok(master.includes("needs.browser-smoke.result == 'success'"));
  assert.ok(master.includes("needs.cors-probes.result == 'success'"));
  assert.ok(master.includes("needs.branch-concurrency.result == 'success'"));
  assert.ok(master.includes("BACKUP_EXECUTED: ${{ needs.backup-restore.outputs.executed }}"));
  assert.ok(master.includes("BRANCH_CONCURRENCY_EXECUTED: ${{ needs.branch-concurrency.outputs.executed }}"));
  assert.ok(master.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(master.includes("WORKFLOW_COMPLETE: ${{ needs.workflow-consolidation.outputs.complete }}"));
  assert.match(master, /e6_ready=false/);
  assert.ok(master.includes('"${source_count}" == "${applied_count}"'));
  assert.ok(master.includes('"${pending_count}" == "0"'));
  assert.ok(master.includes('"${remote_only_count}" == "0"'));
  assert.ok(master.includes('"${missing_required_count}" == "0"'));
  const migrationBlock = master.slice(master.indexOf("  migration-reconciliation:"), master.indexOf("  backup-restore:"));
  assert.ok(migrationBlock.includes('if [[ "$source_count" != "184" && "$source_count" != "185" ]]'));
  assert.ok(migrationBlock.includes('if [[ "$source_count" == "184" ]]'));
  assert.ok(migrationBlock.includes('elif [[ "$source_count" == "185" ]]'));
  assert.ok(migrationBlock.includes('"${applied_count}" != "180"'));
  assert.ok(migrationBlock.includes('"${pending_count}" != "${expected_pending_count}"'));
  assert.ok(migrationBlock.includes('"$source_count" != "184"'));
  assert.ok(migrationBlock.includes('"$source_count" != "185"'));
  assert.match(master, /needs\.migration-reconciliation\.outputs\.e6_ready == 'true'/);
  assert.match(master, /needs: \[quality-contracts, mutation-policy, disposable-migration-replay, backup-restore, branch-concurrency\]/);
  for (const version of ["20261129170000", "20261222144721", "20261223160000", "20261224120000", "20261227162100", "20261228120000"]) {
    assert.ok(master.includes(version), "required migration version must be represented in the source inventory contract: " + version);
  }
  assert.match(master, /confirm_staging_mutations:[\s\S]*?required: true[\s\S]*?type: boolean[\s\S]*?default: false/);
  assert.match(master, /environment: staging/);
  assert.match(master, /timeout-minutes: 30/);
  assert.match(master, /name: Upload sanitized HR E2E evidence/);
  assert.match(master, /artifacts\/hr-onboarding-e2e\.json/);
  assert.match(master, /artifacts\/kds-pos-stock-reconciliation\.json/);
});

test("final Staging push runs disposable replay, PostgreSQL backup/restore and 150-branch preflight on the exact SHA", async () => {
  const master = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  for (const name of ["backup-restore", "branch-concurrency"]) {
    const start = master.indexOf(`  ${name}:`);
    const next = /\n  [a-z0-9_-]+:/.exec(master.slice(start + 1));
    const end = next ? start + 1 + next.index : master.length;
    const block = master.slice(start, end);
    assert.ok(block.includes("github.ref == 'refs/heads/staging'"), name + " runs on Staging push");
    assert.ok(block.includes('"$REF_NAME" == "refs/heads/staging"'), name + " path filter includes Staging");
    assert.ok(block.includes("github.event.pull_request.head.sha || github.sha"), name + " checks out exact candidate SHA");
  }
  const replayStart = master.indexOf("  disposable-migration-replay:");
  const replayNext = /\n  [a-z0-9_-]+:/.exec(master.slice(replayStart + 1));
  const replayEnd = replayNext ? replayStart + 1 + replayNext.index : master.length;
  const replay = master.slice(replayStart, replayEnd);
  assert.ok(replay.includes("github.event_name == 'push' && github.ref == 'refs/heads/staging'"));
  assert.ok(replay.includes("github.event.pull_request.head.sha || github.sha"));
});


test("first error extraction ignores Git checkout branch names and prefers real assertion diagnostics", () => {
  const log = [
    "From https://github.com/dlice8888/dlice-landing-page",
    " * [new branch] fix/finance-fixture-preflight-blocked-not-failed-20261221 -> origin/fix/finance-fixture-preflight-blocked-not-failed-20261221",
    "2026-12-29T12:14:56Z ✔ read-only reconciliation with four or five exact pending hosted migrations is BLOCKED for E6, not FAIL (2.9ms)",
    "AssertionError [ERR_ASSERTION]: procurement receiving contract must execute",
    "##[error]Process completed with exit code 1.",
  ].join(String.fromCharCode(10));
  assert.equal(extractFirstErrorLine(log), "AssertionError [ERR_ASSERTION]: procurement receiving contract must execute");
  const browserLog = [
    "2026-12-29T12:14:56Z ✔ read-only reconciliation with four or five exact pending hosted migrations is BLOCKED for E6, not FAIL (2.9ms)",
    "2026-12-29T12:14:57Z FAIL BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED expected 423 denial",
    "##[error]Process completed with exit code 1.",
  ].join(String.fromCharCode(10));
  assert.equal(extractFirstErrorLine(browserLog), "2026-12-29T12:14:57Z FAIL BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED expected 423 denial");
});

test("a passing security subcheck cannot waive other skipped tenant-security evidence", () => {
  const browserJob = {
    id: 12345, name: "Staging browser smoke", status: "completed", conclusion: "success",
    steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "success" }],
  };
  const needs = {
    "browser-smoke": { result: "success" },
    "tenant-isolation": { result: "skipped" },
    "rest-deny": { result: "success" },
    "provision-reseller-permission-fixture": { result: "success" },
  };
  const checks = [
    "BROWSER-DESKTOP-ERP-LOAD","BROWSER-MOBILE-ERP-LOAD",
    "BROWSER-MOBILE-KITCHEN-WORKSPACE","BROWSER-MOBILE-INVENTORY-WORKSPACE",
    "BROWSER-DESKTOP-PROCUREMENT-WORKSPACE","BROWSER-MOBILE-HOMEPAGE",
    "BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED",
  ].map(label => ({ label, status: "PASS" }));
  const report = buildAcceptanceSummary(
    { ...passing, JOB_RESULTS: JSON.stringify(needs) },
    [browserJob],
    [{ id: 987, name: "staging-browser-smoke-results-42" }],
    { checks },
  );
  assert.equal(report.domains.find(item => item.id === "D16").layers.security.status, "PARTIAL");
});

test("UI validation parser accepts valid JSON and legacy literal newline suffix", () => {
  const report = { checks: [{ label: "BROWSER-DESKTOP-ERP-LOAD", status: "PASS" }] };
  const json = JSON.stringify(report, null, 2);
  assert.deepEqual(parseUiValidationReport(Buffer.from(json + "\n")), report);
  assert.deepEqual(parseUiValidationReport(Buffer.from(json + "\n")), report);
});

test("first error extraction ignores package-script placeholder text and captures browser assertion failures", () => {
  const log = [
    '2026-12-29T11:30:32Z "test": "echo "Error: no test specified" && exit 1"',
    "2026-12-29T11:30:56Z FAIL BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED expected 423 denial",
    "##[error]Process completed with exit code 1.",
  ].join(String.fromCharCode(10));
  assert.equal(extractFirstErrorLine(log), "2026-12-29T11:30:56Z FAIL BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED expected 423 denial");
});

test("browser security probe failure does not downgrade independently passing UI and UX checks", () => {
  const browserJob = {
    id: 12345, name: "Staging browser smoke", status: "completed", conclusion: "failure",
    html_url: "https://github.com/dlice8888/dlice-landing-page/actions/runs/42/job/12345",
    steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "success" }],
  };
  const uiReport = { checks: [
    { label: "BROWSER-DESKTOP-ERP-LOAD", status: "PASS" },
    { label: "BROWSER-MOBILE-ERP-LOAD", status: "PASS" },
    { label: "BROWSER-MOBILE-KITCHEN-WORKSPACE", status: "PASS" },
    { label: "BROWSER-MOBILE-INVENTORY-WORKSPACE", status: "PASS" },
    { label: "BROWSER-DESKTOP-CASHIER-WORKSPACE", status: "PASS" },
    { label: "BROWSER-DESKTOP-KITCHEN-WORKSPACE", status: "PASS" },
    { label: "BROWSER-DESKTOP-INVENTORY-WORKSPACE", status: "PASS" },
    { label: "BROWSER-DESKTOP-PROCUREMENT-WORKSPACE", status: "PASS" },
    { label: "BROWSER-MOBILE-PROCUREMENT-WORKSPACE", status: "PASS" },
    { label: "BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED", status: "FAIL" },
    { label: "BROWSER-MOBILE-HOMEPAGE", status: "PASS" },
  ] };
  const qualityJob = {
    id: 12344, name: "static-checks", status: "completed", conclusion: "success",
    html_url: "https://github.com/dlice8888/dlice-landing-page/actions/runs/42/job/12344",
  };
  const report = buildAcceptanceSummary(
    { ...passing, GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" },
    [qualityJob, browserJob],
    [{ id: 987, name: "staging-browser-smoke-results-42" }],
    uiReport,
  );
  for (const id of ["D01", "D02", "D04", "D06", "D07", "D15", "D18"]) {
    const domain = report.domains.find(item => item.id === id);
    assert.equal(domain.layers.ui.status, "PASS", id + " UI is evaluated from its own desktop/mobile checks");
    assert.equal(domain.layers.ux.status, "PASS", id + " UX is evaluated from its own responsive checks");
    assert.equal(domain.layers.ui.evidence[0].workflow_job_status, "FAIL", "retain the aggregate workflow job failure for traceability");
  }
  assert.equal(report.visual_capture.status, "CAPTURED_AND_VALIDATED");
  for (const id of ["D16", "D18"]) {
    const domain = report.domains.find(item => item.id === id);
    assert.equal(domain.layers.security.status, "FAIL", id + " security reflects the failed public tenant-routing probe");
    assert.equal(domain.layers.security.evidence.find(item => item.job === "Staging browser smoke")?.workflow_job_status, "FAIL");
  }
});

test("domain-specific UI/UX subchecks are explicit, traceable, and mapped to browser smoke", async () => {
  const contract = JSON.parse(await readFile(new URL("../../docs/acceptance/18-domain-contract.json", import.meta.url), "utf8"));
  const expected = {
    D01: ["BROWSER-DESKTOP-ERP-LOAD"],
    D02: ["BROWSER-MOBILE-ERP-LOAD", "BROWSER-DESKTOP-CASHIER-WORKSPACE"],
    D04: ["BROWSER-MOBILE-KITCHEN-WORKSPACE", "BROWSER-DESKTOP-KITCHEN-WORKSPACE"],
    D06: ["BROWSER-MOBILE-INVENTORY-WORKSPACE", "BROWSER-DESKTOP-INVENTORY-WORKSPACE"],
    D07: ["BROWSER-DESKTOP-PROCUREMENT-WORKSPACE", "BROWSER-MOBILE-PROCUREMENT-WORKSPACE"],
    D15: ["BROWSER-DESKTOP-ERP-LOAD"],
    D18: ["BROWSER-DESKTOP-ERP-LOAD", "BROWSER-MOBILE-ERP-LOAD"],
  };
  for (const [domainId, checks] of Object.entries(expected)) {
    const domain = contract.domains.find(item => item.id === domainId);
    for (const layerId of ["ui", "ux"]) {
      const layer = domain.required_layers.find(item => item.id === layerId);
      assert.ok(layer.job_ids.includes("browser-smoke"), domainId + " " + layerId + " must retain the job evidence link");
      assert.ok(checks.every(check => (layer.check_ids || []).includes(check)), domainId + " " + layerId + " must map its actual UI checks");
    }
  }
  for (const domainId of ["D16", "D18"]) {
    const security = contract.domains.find(item => item.id === domainId).required_layers.find(item => item.id === "security");
    assert.ok(security.job_ids.includes("browser-smoke"));
    assert.ok(security.check_ids.includes("BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED"));
  }
});

test("responsive UI check IDs are unique and every mapped viewport is captured by browser smoke", async () => {
  const contract = JSON.parse(await readFile(new URL("../../docs/acceptance/18-domain-contract.json", import.meta.url), "utf8"));
  const browser = await readFile(new URL("../staging/browser-smoke.mjs", import.meta.url), "utf8");
  const checks = [
    "BROWSER-DESKTOP-CASHIER-WORKSPACE",
    "BROWSER-DESKTOP-KITCHEN-WORKSPACE",
    "BROWSER-DESKTOP-INVENTORY-WORKSPACE",
    "BROWSER-MOBILE-PROCUREMENT-WORKSPACE",
  ];
  for (const check of checks) {
    assert.ok(browser.includes(`"${check}"`), `browser smoke must execute ${check}`);
    const mapped = contract.domains.flatMap(domain => domain.required_layers
      .filter(layer => ["ui", "ux"].includes(layer.id) && (layer.check_ids || []).includes(check))
      .map(layer => `${domain.id}:${layer.id}`));
    assert.ok(mapped.length >= 2, `${check} must be mapped to UI and UX evidence`);
  }
});

test("repository test inventory is complete, domain-layer mapped, and execution traceable", () => {
  const report = buildAcceptanceSummary({
    CANDIDATE_SHA: "inventory-sha",
    GITHUB_RUN_ID: "84",
    GITHUB_REPOSITORY: "dlice8888/dlice-landing-page",
    GITHUB_SERVER_URL: "https://github.com",
  });
  assert.equal(report.coverage.test_inventory_total, 263);
  assert.equal(report.coverage.test_inventory_wired, 263);
  assert.equal(report.coverage.test_inventory_not_wired, 0);
  assert.equal(report.coverage.test_inventory_domain_layer_cells, 104);
  assert.equal(report.coverage.domain_layers_with_any_evidence, 125);
  assert.equal(report.coverage.domain_layers_without_any_evidence, 19);
  assert.equal(report.coverage.test_only_domain_layers, 0);
  assert.equal(report.coverage.job_only_domain_layers, 21);
  const franchise = report.domains.find(domain => domain.id === "D13");
  assert.ok(franchise.layers.business_process.tests.some(test => test.path === "tests/contracts/franchise-expansion-contract.test.mjs"));
  const wired = report.test_inventory.tests.find(test => test.path === "supabase/functions/staging-tenant-session/claims_test.ts");
  assert.equal(wired.execution_state, "WIRED");
  assert.deepEqual(wired.execution_job_ids, ["quality-contracts"]);
  assert.equal(wired.source_url, "https://github.com/dlice8888/dlice-landing-page/blob/inventory-sha/supabase/functions/staging-tenant-session/claims_test.ts");
  assert.ok(report.domains.find(domain => domain.id === "D16").layers.security.tests.some(test => test.path === wired.path));
});

test("a direct layer PASS is downgraded when its mapped quality-suite tests are skipped", () => {
  const report = buildAcceptanceSummary({
    ...passing,
    JOB_RESULTS: JSON.stringify({
      "disposable-migration-replay": { result: "success" },
      "quality-contracts": { result: "skipped" },
    }),
  });
  const executiveDatabase = report.domains.find(domain => domain.id === "D01").layers.database;
  assert.equal(executiveDatabase.status, "PARTIAL");
  assert.ok(executiveDatabase.tests.some(test => test.status === "NOT_RUN"));
});

test("wired domain test evidence stays PARTIAL when only the global quality suite passes", () => {
  const report = buildAcceptanceSummary({
    ...passing,
    CANDIDATE_SHA: "inventory-sha",
    JOB_RESULTS: JSON.stringify({ "quality-contracts": { result: "success" } }),
  });
  const franchise = report.domains.find(domain => domain.id === "D13");
  assert.equal(franchise.layers.business_process.status, "PARTIAL");
  assert.ok(franchise.layers.business_process.tests.some(test => test.status === "PASS"));
});

test("acceptance contract vocabulary includes every status emitted by the dashboard", async () => {
  const contract = JSON.parse(await readFile(new URL("../../docs/acceptance/18-domain-contract.json", import.meta.url), "utf8"));
  for (const status of ["PASS", "PARTIAL", "FAIL", "BLOCKED", "SKIPPED", "IN_PROGRESS", "NOT_RUN"]) {
    assert.ok(contract.status_vocabulary.includes(status), `missing status vocabulary entry: ${status}`);
  }
});

test("dashboard attributes the first skipped or unrun layer as an issue without fabricating an error", () => {
  const report = buildAcceptanceSummary(
    { GITHUB_RUN_ID: "77", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" },
    [{ id: 77, name: "Staging browser smoke", conclusion: "skipped", status: "completed", html_url: "https://github.com/example/job/77" }],
  );
  const owner = report.domains.find(domain => domain.id === "D01");
  const firstIssueLayer = Object.entries(owner.layers).find(([, layer]) => layer.status !== "PASS");
  assert.ok(firstIssueLayer);
  assert.equal(firstIssueLayer[1].first_error, null);
  assert.ok(firstIssueLayer[1].first_issue);
  assert.equal(owner.first_issue_layer, firstIssueLayer[0]);
  assert.equal(owner.first_issue_status, firstIssueLayer[1].status);
  assert.equal(owner.first_issue, firstIssueLayer[1].first_issue);
});

test("business learning dashboard always exposes 18 domains and eight evidence layers", () => {
  const report = buildAcceptanceSummary({ CANDIDATE_SHA: "dashboard-sha", GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" });
  assert.equal(report.domain_count, 18);
  assert.equal(report.layer_count, 8);
  assert.equal(report.product, "D’Lice Business System Acceptance & Learning Dashboard");
  assert.equal(report.workflow_job_count, 40);
  assert.equal(report.coverage.workflow_jobs_mapped, 40);
  assert.equal(report.coverage.domain_layers_mapped, 125);
  assert.equal(report.coverage.domain_layers_unmapped, 19);
  assert.equal(report.visual_capture.status, "NOT_CAPTURED");
  assert.match(report.visual_capture.validation_note, /Screenshot capture proves rendering occurred; UI\/UX PASS requires separate viewport, overflow, accessibility and interaction assertions\./);
  assert.match(report.learning_guide_url, /docs\/acceptance\/18-domain-acceptance\.md$/);
  assert.equal(report.domains.length, 18);
  for (const domain of report.domains) {
    assert.deepEqual(Object.keys(domain.layers), ["database","business_process","backend_api","integrations","security","ui","ux","performance"]);
    assert.ok(["PASS","PARTIAL","FAIL","BLOCKED","SKIPPED","NOT_RUN","IN_PROGRESS"].includes(domain.status));
  }
});


test("P01-P15 domain evidence is attributed from its own JSONL sub-suite, independently of the combined job failure", () => {
  const tenantRows = Array.from({length:15},(_,index)=>JSON.stringify({probeId:"P"+String(index+1).padStart(2,"0"),status:"PASS",executed:true}));
  const tenant = parseTenantIsolationEvidence(tenantRows.join("\n"));
  const cross = parseCrossModuleEvidence(JSON.stringify({probeId:"FINANCE-OWN-TENANT-READ",status:"FAIL",executed:true,authorizationEvaluated:true,evidence:{httpStatus:500}}));
  const report = buildAcceptanceSummary(
    { ...passing, JOB_RESULTS: JSON.stringify({"tenant-isolation":{result:"failure",outputs:{}}}) },
    [{id:77,name:"Run read-only role-based P01-P15",conclusion:"failure",status:"completed",html_url:"https://github.com/job/77"}],
    [], null, null, tenant, cross,
  );
  assert.equal(report.tenant_isolation_evidence.status,"PASS");
  assert.equal(report.tenant_isolation_evidence.pass,15);
  const tenantDomain = report.domains.find(domain=>domain.id==="D16");
  assert.equal(tenantDomain.layers.security.evidence.find(item=>item.subcheck==="P01-P15 tenant-isolation JSONL").status,"PASS");
  const finance = report.domains.find(domain=>domain.id==="D11");
  assert.equal(finance.layers.backend_api.status,"FAIL");
  assert.equal(finance.layers.security.status,"FAIL");
  assert.equal(finance.layers.security.evidence.find(item=>item.subcheck==="cross-module-negative-evidence.jsonl").http_status,500);
});
test("cross-module gate is attributed independently when the combined tenant job fails", () => {
  const tenantRows = Array.from({length:15},(_,index)=>JSON.stringify({probeId:"P"+String(index+1).padStart(2,"0"),status:index===0?"FAIL":"PASS",executed:true}));
  const tenant = parseTenantIsolationEvidence(tenantRows.join("\n"));
  const cross = parseCrossModuleEvidence(JSON.stringify({probeId:"FINANCE-MANAGER-DENY",status:"PASS",executed:true,authorizationEvaluated:true,evidence:{httpStatus:403}}));
  const report = buildAcceptanceSummary(
    { ...passing, TENANT:"failure", CROSS_MODULE:"failure", JOB_RESULTS:JSON.stringify({"tenant-isolation":{result:"failure",outputs:{}}}) },
    [{id:79,name:"Run read-only role-based P01-P15",conclusion:"failure",status:"completed"}],
    [], null, null, tenant, cross,
  );
  assert.equal(report.gates.tenant_isolation_p01_p15,"FAIL");
  assert.equal(report.gates.cross_module_write_boundaries,"PASS");
});
test("missing cross-module sub-suite artifact remains BLOCKED, not inherited from the combined job", () => {
  const report = buildAcceptanceSummary(
    { ...passing, CROSS_MODULE:"failure", JOB_RESULTS:JSON.stringify({"tenant-isolation":{result:"failure",outputs:{}}}) },
    [{id:80,name:"Run read-only role-based P01-P15",conclusion:"failure",status:"completed"}],
  );
  assert.equal(report.gates.cross_module_write_boundaries,"BLOCKED");
  assert.equal(report.blocked_reasons.cross_module_write_boundaries,"cross_module_subsuite_artifact_missing");
});
test("missing or unexecuted tenant probes remain BLOCKED and never inherit a parent-job PASS", () => {
  const tenant = parseTenantIsolationEvidence(JSON.stringify({probeId:"P01",status:"PASS",executed:true}));
  assert.equal(tenant.status,"BLOCKED");
  assert.equal(tenant.missing.length,14);
  assert.equal(tenant.pass,1);
});
test("missing tenant sub-suite artifact is BLOCKED even when the combined job fails", () => {
  const report = buildAcceptanceSummary(
    { ...passing, TENANT: "failure", JOB_RESULTS: JSON.stringify({"tenant-isolation":{result:"failure",outputs:{}}}) },
    [{id:78,name:"Run read-only role-based P01-P15",conclusion:"failure",status:"completed"}],
  );
  assert.equal(report.gates.tenant_isolation_p01_p15,"BLOCKED");
  assert.equal(report.blocked_reasons.tenant_isolation_p01_p15,"tenant_isolation_subsuite_artifact_missing");
  const tenantDomain = report.domains.find(domain=>domain.id==="D16");
  assert.equal(tenantDomain.layers.security.evidence.find(item=>item.subcheck==="P01-P15 tenant-isolation JSONL").status,"BLOCKED");
});
test("cross-module Finance denial blocked before authorization is not mislabeled as an authorization PASS", () => {
  const cross = parseCrossModuleEvidence(JSON.stringify({probeId:"FINANCE-OWN-TENANT-READ",status:"BLOCKED",executed:true,authorizationEvaluated:false,evidence:{httpStatus:423}}));
  assert.equal(cross.finance_own_tenant_read.status,"BLOCKED");
  assert.equal(cross.finance_own_tenant_read.authorization_evaluated,false);
  assert.equal(cross.finance_own_tenant_read.http_status,423);
});

test("browser screenshot artifacts are reported as capture, never as UI/UX PASS", () => {
  const report = buildAcceptanceSummary(
    { ...passing, GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" },
    [],
    [{ id: 99, name: "staging-browser-smoke-results-42" }],
  );
  assert.equal(report.visual_capture.status, "CAPTURED_NOT_VISUALLY_VALIDATED");
  assert.equal(report.visual_capture.artifacts[0].url, "https://github.com/dlice8888/dlice-landing-page/actions/runs/42/artifacts/99");
  assert.ok(report.domains.every(d => d.layers.ui.status === "NOT_RUN" && d.layers.ux.status === "NOT_RUN"));
  const successfulJobWithoutParsedChecks = {
    id: 11, name: "Staging browser smoke", conclusion: "success", status: "completed",
    steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "success" }],
  };
  const missingReport = buildAcceptanceSummary(
    { ...passing, GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" },
    [successfulJobWithoutParsedChecks],
    [{ id: 99, name: "staging-browser-smoke-results-42" }],
  );
  assert.ok(missingReport.domains.every(d => d.layers.ui.status === "NOT_RUN" && d.layers.ux.status === "NOT_RUN"));
});

test("domain evidence resolves YAML job IDs through needs results and keeps skipped work out of PASS", () => {
  const needs = {
    "procurement-requisition-contract": { result: "success", outputs: {} },
    "procurement-receiving-contract": { result: "skipped", outputs: {} },
    "disposable-migration-replay": { result: "success", outputs: {} },
  };
  const report = buildAcceptanceSummary({ JOB_RESULTS: JSON.stringify(needs) }, [
    { id: 11, name: "procurement-requisition-contract", conclusion: "success", status: "completed", html_url: "https://github.com/job/11" },
    { id: 12, name: "procurement-receiving-contract", conclusion: "skipped", status: "completed", html_url: "https://github.com/job/12" },
    { id: 13, name: "Full disposable local Supabase migration replay", conclusion: "success", status: "completed", html_url: "https://github.com/job/13" },
  ]);
  const procurement = report.domains.find(d => d.id === "D07");
  assert.equal(procurement.layers.business_process.status, "PARTIAL");
  assert.equal(procurement.layers.business_process.evidence[0].status, "PASS");
  assert.equal(procurement.layers.business_process.evidence[1].status, "SKIPPED");
  assert.notEqual(procurement.status, "PASS");
});

test("domain failures retain a direct job URL for drill-down", () => {
  const needs = { "procurement-requisition-contract": { result: "failure", outputs: {} } };
  const report = buildAcceptanceSummary({ JOB_RESULTS: JSON.stringify(needs) }, [
    { id: 777, name: "procurement-requisition-contract", conclusion: "failure", status: "completed", html_url: "https://github.com/dlice8888/dlice-landing-page/actions/runs/1/job/777" },
  ]);
  const procurement = report.domains.find(d => d.id === "D07");
  assert.equal(procurement.status, "FAIL");
  assert.equal(procurement.first_failure_job, "procurement-requisition-contract");
  assert.equal(procurement.first_failure_url, "https://github.com/dlice8888/dlice-landing-page/actions/runs/1/job/777");
});

test("Staging push unconditionally executes priority domain probes and browser screenshots are retained", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  for (const id of ["procurement-requisition-contract","procurement-receiving-contract","procurement-contract","kitchen-kds-offline-contract","stock-transfer-tenant-boundary","owner-command-center-contract","owner-command-center-runtime","internal-table-deny-policy-contract","rest-deny","branch-operations-disposable-replay","crm-disposable-replay","public-p0","cors-probes","browser-smoke"]) {
    const start = workflow.indexOf(`  ${id}:`);
    const next = /\n  [a-z0-9_-]+:/.exec(workflow.slice(start + 1));
    const block = workflow.slice(start, next ? start + 1 + next.index : workflow.length);
    assert.ok(block.includes("github.event_name == 'push' && github.ref == 'refs/heads/staging'"), id + " must run on Staging push");
  }
  assert.ok(workflow.includes("artifacts/ui-ux/"));
});

test("hosted migration dry-run captures both stdout and stderr before verifying the exact pending set", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  assert.ok(workflow.includes("supabase db push --include-all --dry-run --remote 2>&1 | tee /tmp/staging-migration-dry-run.txt"));
});


test("browser screenshots never certify UI or UX layers without dedicated validation jobs", () => {
  const jobs = [
    { id: 10, name: "Staging browser smoke", conclusion: "success", status: "completed", html_url: "https://github.com/example/job/10" },
  ];
  const report = buildAcceptanceSummary({ GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" }, jobs, [{ id: 99, name: "staging-browser-smoke-results-42" }]);
  for (const domainId of ["D01", "D02", "D15", "D18"]) {
    const domain = report.domains.find(item => item.id === domainId);
    assert.equal(domain.layers.ui.status, "NOT_RUN");
    assert.equal(domain.layers.ux.status, "NOT_RUN");
    assert.equal(domain.layers.ui.capture_only, true);
    assert.equal(domain.layers.ux.capture_only, true);
  }
  assert.equal(report.visual_capture.status, "CAPTURED_NOT_VISUALLY_VALIDATED");
});


test("generic ERP shell checks never certify unmapped business-domain UI or UX", () => {
  const base = { GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" };
  const job = { id: 10, name: "Staging browser smoke", conclusion: "success", status: "completed", steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "success" }] };
  const artifact = [{ id: 99, name: "staging-browser-smoke-results-42" }];
  const uiReport = { checks: [
    { label: "BROWSER-DESKTOP-ERP-LOAD", status: "PASS" },
    { label: "BROWSER-MOBILE-ERP-LOAD", status: "PASS" },
    { label: "BROWSER-MOBILE-HOMEPAGE", status: "PASS" },
  ] };
  const report = buildAcceptanceSummary(base, [job], artifact, uiReport);
  for (const id of ["D03", "D08", "D09", "D11", "D13", "D14"]) {
    const domain = report.domains.find(item => item.id === id);
    assert.equal(domain.layers.ui.status, "NOT_RUN", id + " UI needs a domain-specific check ID");
    assert.equal(domain.layers.ux.status, "NOT_RUN", id + " UX needs a domain-specific check ID");
  }
});

test("desktop/mobile UI/UX layer PASS requires the named responsive assertion step, not screenshots alone", () => {
  const artifact = [{ id: 100, name: "staging-browser-smoke-results-42" }];
  const base = { GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" };
  const job = { id: 10, name: "Staging browser smoke", conclusion: "success", status: "completed", html_url: "https://github.com/example/job/10", steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "success" }] };
  const uiReport = { checks: [
    "BROWSER-DESKTOP-ERP-LOAD","BROWSER-MOBILE-ERP-LOAD",
    "BROWSER-MOBILE-KITCHEN-WORKSPACE","BROWSER-MOBILE-INVENTORY-WORKSPACE",
    "BROWSER-DESKTOP-CASHIER-WORKSPACE","BROWSER-DESKTOP-KITCHEN-WORKSPACE",
    "BROWSER-DESKTOP-INVENTORY-WORKSPACE","BROWSER-DESKTOP-PROCUREMENT-WORKSPACE",
    "BROWSER-MOBILE-PROCUREMENT-WORKSPACE","BROWSER-MOBILE-HOMEPAGE",
  ].map(label => ({ label, status: "PASS" })) };
  const qualityJob = { id: 9, name: "static-checks", conclusion: "success", status: "completed", html_url: "https://github.com/example/job/9" };
  const report = buildAcceptanceSummary(base, [qualityJob, job], artifact, uiReport);
  for (const id of ["D01", "D02", "D04", "D06", "D07", "D15", "D18"]) {
    const domain = report.domains.find(x => x.id === id);
    assert.equal(domain.layers.ui.status, "PASS");
    assert.equal(domain.layers.ux.status, "PASS");
  }
  const screenshotOnly = buildAcceptanceSummary(base, [{ ...job, steps: [{ name: "Upload browser result log", conclusion: "success" }] }], artifact);
  for (const id of ["D01", "D02", "D15", "D18"]) {
    const domain = screenshotOnly.domains.find(x => x.id === id);
    assert.equal(domain.layers.ui.status, "NOT_RUN");
    assert.equal(domain.layers.ux.status, "NOT_RUN");
  }
});


test("dashboard reports per-layer first errors and links evidence inside each of eight layer cells", async () => {
  const source = await readFile(new URL("../../scripts/staging/master-acceptance-summary.mjs", import.meta.url), "utf8");
  assert.match(source, /first_error:null,first_issue:/);
  assert.match(source, /layer\.first_error = await firstError/);
  assert.match(source, /const layerCell = layer =>/);
  for (const heading of ["Database","Business Process","Backend/API","Integrations","Security","UI","UX","Performance"]) assert.ok(source.includes(heading));
});

test("visual capture becomes validated only when the dedicated desktop/mobile assertion step succeeds", () => {
  const base = { GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" };
  const artifact = [{ id: 99, name: "staging-browser-smoke-results-42" }];
  const job = { id: 10, name: "Staging browser smoke", conclusion: "success", status: "completed", steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "success" }] };
  const uiReport = { checks: [
    "BROWSER-DESKTOP-ERP-LOAD",
    "BROWSER-MOBILE-ERP-LOAD",
    "BROWSER-MOBILE-KITCHEN-WORKSPACE",
    "BROWSER-MOBILE-INVENTORY-WORKSPACE",
    "BROWSER-DESKTOP-CASHIER-WORKSPACE",
    "BROWSER-DESKTOP-KITCHEN-WORKSPACE",
    "BROWSER-DESKTOP-INVENTORY-WORKSPACE",
    "BROWSER-DESKTOP-PROCUREMENT-WORKSPACE",
    "BROWSER-MOBILE-PROCUREMENT-WORKSPACE",
    "BROWSER-MOBILE-HOMEPAGE",
  ].map(label => ({ label, status: "PASS" })) };
  const report = buildAcceptanceSummary(base, [job], artifact, uiReport);
  assert.equal(report.visual_capture.status, "CAPTURED_AND_VALIDATED");
  const captureOnly = buildAcceptanceSummary(base, [{ ...job, steps: [] }], artifact);
  assert.equal(captureOnly.visual_capture.status, "CAPTURED_NOT_VISUALLY_VALIDATED");
});


test("responsive UI/UX assertion failures remain FAIL and are not hidden as screenshot-only NOT_RUN", () => {
  const base = { GITHUB_RUN_ID: "42", GITHUB_REPOSITORY: "dlice8888/dlice-landing-page", GITHUB_SERVER_URL: "https://github.com" };
  const failedJob = { id: 10, name: "Staging browser smoke", conclusion: "failure", status: "completed", steps: [{ name: "Run responsive UI/UX assertions (desktop and mobile)", conclusion: "failure" }] };
  const report = buildAcceptanceSummary(base, [failedJob], [{ id: 99, name: "staging-browser-smoke-results-42" }]);
  for (const id of ["D01", "D02", "D15", "D18"]) {
    const domain = report.domains.find(x => x.id === id);
    assert.equal(domain.layers.ui.status, "FAIL");
    assert.equal(domain.layers.ux.status, "FAIL");
  }
});


test("Vercel deployment bypass header is scoped to the Staging Preview origin only", async () => {
  const browser = await readFile(new URL("../staging/browser-smoke.mjs", import.meta.url), "utf8");
  assert.ok(browser.includes('await page.route("**/*"'));
  assert.ok(browser.includes("requestUrl.origin === parsed.origin"));
  assert.ok(browser.includes('delete headers["x-vercel-protection-bypass"]'));
  assert.ok(!browser.includes("setExtraHTTPHeaders"), "global extra headers leak the Vercel bypass header to cross-origin Supabase and font requests");
});


test("browser smoke scopes the Vercel bypass credential to the exact Preview origin", async () => {
  const source = await readFile(new URL("../staging/browser-smoke.mjs", import.meta.url), "utf8");
  assert.match(source, /delete headers\["x-vercel-protection-bypass"\]/);
  assert.match(source, /requestUrl\.origin === parsed\.origin/);
  assert.match(source, /Never leak it to/);
});


test("browser smoke records HTTP status, method and URL for every failing response", async () => {
  const source = await readFile(new URL("../staging/browser-smoke.mjs", import.meta.url), "utf8");
  assert.match(source, /http_errors:\s*\[\]/);
  assert.match(source, /page\.on\("response", async response =>/);
  assert.match(source, /status: response\.status\(\)/);
  assert.match(source, /url: response\.url\(\)/);
  assert.match(source, /runtimeDiagnostics\.http_errors\.length/);
});


test("browser smoke recognizes only verified public tenant-routing 423 responses as expected fail-closed evidence", async () => {
  const source = await readFile(new URL("../staging/browser-smoke.mjs", import.meta.url), "utf8");
  assert.match(source, /expected_fail_closed_denials:\s*\[\]/);
  assert.match(source, /response\.status\(\) === 423/);
  assert.match(source, /protectedActions\.has\(payload\.action\)/);
  assert.match(source, /expectedMessage/);
  assert.match(source, /access-control-allow-origin/);
  assert.match(source, /PUBLIC_TENANT_ROUTING_RELEASED=false; deny-by-design/);
  assert.match(source, /BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED/);
  assert.match(source, /desktop\.request\.post/);
  assert.match(source, /origin: parsed\.origin/);
  assert.match(source, /access-control-allow-origin/);
  assert.match(source, /runtimeDiagnostics\.http_errors\.push/);
});


test("hosted migration dry-run evidence is bound to ordered SHA-256 and Git blob provenance", async () => {
  const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
  assert.match(workflow, /Build ordered migration checksum and Git provenance manifest/);
  assert.match(workflow, /sha256sum "\$file"/);
  assert.match(workflow, /git rev-parse "HEAD:\$file"/);
  assert.match(workflow, /staging-migration-provenance\.tsv\.sha256/);
  assert.match(workflow, /Dry-run migration order differs from the canonical five-version sequence/);
  const orderedVersions = ["20261129170000", "20261223160000", "20261224120000", "20261227162100", "20261228120000"].map(version => workflow.indexOf(version));
  assert.ok(orderedVersions.every((position, index) => position >= 0 && (index === 0 || position > orderedVersions[index - 1])));
});

test("dashboard verifies ordered five-migration SHA-256 and Git provenance manifest", () => {
  const versions = ["20261129170000","20261223160000","20261224120000","20261227162100","20261228120000"];
  const rows = versions.map((version,index) => [
    String(index + 1), version, `${version}_verified_migration.sql`,
    "a".repeat(64), "b".repeat(40), "c".repeat(40),
  ].join("\t"));
  const manifest = Buffer.from(["sequence\tversion\tfilename\tsha256\tgit_blob\tcommit", ...rows, ""].join("\n"));
  const checksum = createHash("sha256").update(manifest).digest("hex");
  const report = parseMigrationProvenanceManifest(manifest, `${checksum}  staging-migration-provenance.tsv.sha256`);
  assert.equal(report.status, "PASS");
  assert.equal(report.count, 5);
  assert.equal(report.order_verified, true);
  assert.equal(report.provenance_verified, true);
  assert.equal(report.checksum.verified, true);
  const corrupted = Buffer.from(manifest.toString("utf8").replace("20261223160000", "20261224120000"));
  const invalid = parseMigrationProvenanceManifest(corrupted, `${checksum}  staging-migration-provenance.tsv.sha256`);
  assert.equal(invalid.status, "FAIL");
  assert.equal(invalid.checksum.verified, false);
  assert.equal(buildAcceptanceSummary().migration_provenance.status, "NOT_RUN");
});

test("dashboard source loads the migration provenance artifact and renders checksum details", async () => {
  const source = await readFile(new URL("../../scripts/staging/master-acceptance-summary.mjs", import.meta.url), "utf8");
  assert.match(source, /staging-migration-history-reconciliation/);
  assert.match(source, /parseMigrationProvenanceManifest\(manifest\.content,checksum\.content\)/);
  assert.match(source, /Hosted migration provenance/);
  assert.match(source, /migration_provenance\.checksum\.verified/);
});

test("Franchise RPC contract is mapped to the backend API acceptance layer without claiming integrations", async () => {
  const contract = JSON.parse(await readFile(new URL("../../docs/acceptance/18-domain-contract.json", import.meta.url), "utf8"));
  const franchise = contract.domains.find(domain => domain.id === "D13");
  assert.ok(franchise.required_layers.find(layer => layer.id === "backend_api").job_ids.includes("quality-contracts"));
  const testEntry = contract.test_inventory.find(entry => entry.path === "tests/contracts/franchise-expansion-contract.test.mjs");
  assert.ok(testEntry.layer_ids.includes("backend_api"));
  assert.ok(!franchise.required_layers.find(layer => layer.id === "integrations").job_ids.length,
    "Franchise royalty/partner integrations are not implemented or evidenced; keep this cell open");
});


test("dashboard exposes domain/layer status counts and traceable first-issue evidence", () => {
  const report = buildAcceptanceSummary({ ...passing, CONFIRM_MUTATIONS: "false" });
  assert.equal(Object.values(report.status_counts.domains).reduce((sum,count) => sum + count, 0), 18);
  assert.equal(Object.values(report.status_counts.layers).reduce((sum,count) => sum + count, 0), 144);
  assert.equal(report.domains.length, 18);
  for (const domain of report.domains) {
    assert.ok(domain.first_issue_detail, domain.id + " must expose its first non-PASS layer evidence");
    assert.ok(domain.first_issue_detail.layer);
    assert.ok(["PASS","PARTIAL","FAIL","BLOCKED","IN_PROGRESS","NOT_RUN"].includes(domain.first_issue_detail.status));
    assert.ok(Array.isArray(domain.first_issue_detail.jobs));
    assert.ok(Array.isArray(domain.first_issue_detail.tests));
    assert.ok(Array.isArray(domain.first_issue_detail.artifacts));
  }
});
