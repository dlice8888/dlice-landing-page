import { mkdir, writeFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

function classifyResult(result) {
  if (result === "success") return "PASS";
  if (result === "failure") return "FAIL";
  // A skipped/cancelled job is not an authorization failure and is never a PASS.
  // In this acceptance chain, it means the required gate did not execute.
  return "BLOCKED";
}

export function buildAcceptanceSummary(env = process.env) {
  const raw = {
    quality_contracts: env.QUALITY,
    mutation_policy: env.POLICY,
    backup_restore_preflight: env.BACKUP,
    branch_concurrency_preflight: env.BRANCH_CONCURRENCY,
    public_p0: env.PUBLIC_P0,
    browser_smoke: env.BROWSER_SMOKE,
    cors_probes: env.CORS,
    workflow_consolidation: env.WORKFLOW,
    tenant_isolation_p01_p15: env.TENANT,
    cross_module_write_boundaries: env.CROSS_MODULE,
    migration_reconciliation: env.MIGRATION,
    authenticated_e6: env.E6,
  };
  const gates = Object.fromEntries(
    Object.entries(raw).map(([name, result]) => [
      name,
      name === "workflow_consolidation" && result === "success" && env.WORKFLOW_COMPLETE !== "true"
        ? "BLOCKED"
        : name === "migration_reconciliation" && result === "success" && env.MIGRATION_E6_READY !== "true"
        ? "BLOCKED"
        : name === "backup_restore_preflight" && result === "success" && env.BACKUP_EXECUTED !== "true"
        ? "BLOCKED"
        : name === "branch_concurrency_preflight" && result === "success" && env.BRANCH_CONCURRENCY_EXECUTED !== "true"
        ? "BLOCKED"
        : classifyResult(result),
    ]),
  );
  const blockedReasons = {};
  for (const [name, result] of Object.entries(raw)) {
    if (gates[name] === "BLOCKED") {
      blockedReasons[name] = name === "cross_module_write_boundaries" && result === "blocked"
        ? "release_gate_closed_before_mutation_authorization"
        : name === "backup_restore_preflight" && result === "success" && env.BACKUP_EXECUTED !== "true"
        ? "backup_restore_step_not_executed"
        : name === "branch_concurrency_preflight" && result === "success" && env.BRANCH_CONCURRENCY_EXECUTED !== "true"
          ? "branch_concurrency_step_not_executed"
          : name === "workflow_consolidation" && result === "success" && env.WORKFLOW_COMPLETE === "false"
        ? "workflow_inventory_not_yet_consolidated"
        : name === "workflow_consolidation" && result === "success" && env.WORKFLOW_COMPLETE !== "true"
          ? "workflow_inventory_completion_not_proven"
          : name === "migration_reconciliation" && result === "success" && env.MIGRATION_E6_READY === "false"
        ? "hosted_migrations_pending_operator_approval"
        : name === "migration_reconciliation" && result === "success" && env.MIGRATION_E6_READY !== "true"
          ? "migration_readiness_not_proven"
          : name === "authenticated_e6" && env.CONFIRM_MUTATIONS !== "true"
            ? "mutation_confirmation_not_provided"
            : result === "cancelled"
          ? "job_cancelled_before_acceptance"
          : result === "skipped"
            ? "required_gate_not_executed"
            : "job_result_missing_or_unrecognized";
    }
  }
  const hasFailure = Object.values(gates).includes("FAIL");
  const allPass = Object.values(gates).every((status) => status === "PASS");
  return {
    schema_version: 2,
    candidate_sha: env.CANDIDATE_SHA || null,
    status: hasFailure ? "FAIL" : allPass ? "PASS" : "BLOCKED",
    gates,
    blocked_reasons: blockedReasons,
    confirmations: {
      read_only_migration_reconciliation: env.CONFIRM_READ_ONLY === "true",
      staging_mutations: env.CONFIRM_MUTATIONS === "true",
    },
    release_gates_opened: false,
    business_payloads_sent_by_orchestrator: false,
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const report = buildAcceptanceSummary();
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/master-acceptance-summary.json", JSON.stringify(report, null, 2) + "\n");
  console.log(JSON.stringify(report, null, 2));
  if (report.status === "FAIL") process.exitCode = 1;
}
