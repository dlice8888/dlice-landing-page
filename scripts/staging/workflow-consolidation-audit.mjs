import { appendFileSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const workflowDir = ".github/workflows";
const masterName = "dlice-master-staging-acceptance.yml";
const workflowFiles = readdirSync(workflowDir)
  .filter((name) => /\.ya?ml$/i.test(name))
  .sort();
const blockers = [];
const failures = [];

if (workflowFiles.length !== 1) {
  blockers.push("Expected exactly one workflow YAML in " + workflowDir + "; found " + workflowFiles.length + ": " + workflowFiles.join(", "));
}
if (workflowFiles.length === 1 && workflowFiles[0] !== masterName) {
  failures.push("The sole workflow must be " + masterName);
}

for (const name of workflowFiles) {
  const source = readFileSync(join(workflowDir, name), "utf8");
  if (/uses:\s*\.\/\.github\/workflows\//.test(source)) {
    blockers.push(name + ": reusable workflow YAML reference remains under .github/workflows");
  }
}

if (workflowFiles.includes(masterName)) {
  const master = readFileSync(join(workflowDir, masterName), "utf8");
  for (const required of [
    "workflow_dispatch:",
    "schedule:",
    "mutation-policy:",
    "permissions:",
    "concurrency:",
    "acceptance-summary:",
    "confirm_staging_mutations:",
    "confirm_staging_procurement_mutations:",
    "confirm_staging_access_verification:",
    "confirm_staging_pos_mutations:",
    "confirm_owner_price_import:",
    "confirm_reseller_price_boundaries:",
    "confirm_reseller_e6_mutations:",
    "confirm_cookies_order_mutations:",
    "confirm_reseller_order_mutations:",
    "confirm_reseller_permission_fixture:",
    "confirm_qa_finance_controller_provisioning:",
    "confirm_create_it_identity:",
    "quality-contracts:",
    "mutation-policy:",
    "legacy-contract-path-filter:",
    "backup-restore:",
    "branch-concurrency:",
    "public-p0:",
    "browser-smoke:",
    "cors-probes:",
    "owner-command-center-contract:",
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
    "owner-cashier-access-attestation:",
    "owner-import:",
    "resolver-boundaries:",
    "authenticated-reseller-e6:",
    "cookies-reseller-order:",
    "authenticated-reseller-order:",
    "provision-reseller-permission-fixture:",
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
    "tenant-isolation:",
    "migration-reconciliation:",
    "authenticated-e6:",
    "acceptance-summary:",
  ]) {
    if (!master.includes(required)) failures.push("Master workflow is missing required control: " + required);
  }
  if (!/confirm_staging_mutations:[\s\S]{0,240}?default:\s*false/.test(master)) {
    failures.push("Mutation confirmation must be a required boolean defaulting to false");
  }
  const confirmationInputs = [
    "confirm_read_only_reconciliation",
    "confirm_staging_mutations",
    "confirm_staging_procurement_mutations",
    "confirm_staging_access_verification",
    "confirm_staging_pos_mutations",
    "confirm_cashier_access_attestation",
    "confirm_owner_price_import",
    "confirm_reseller_price_boundaries",
    "confirm_reseller_e6_mutations",
    "confirm_cookies_order_mutations",
    "confirm_reseller_order_mutations",
    "confirm_reseller_permission_fixture",
    "confirm_qa_finance_controller_provisioning",
    "confirm_create_it_identity",
    "confirm_owner_auth_repair",
    "confirm_e6_fixture_cleanup",
  ];
  for (const input of confirmationInputs) {
    const pattern = new RegExp(input + ":[\\s\\S]{0,240}?required:\\s*true[\\s\\S]{0,120}?default:\\s*false");
    if (!pattern.test(master)) failures.push(input + " must be required and default to false");
  }

  if (!master.includes("github.event.pull_request.head.sha || github.sha")) {
    failures.push("Master workflow must resolve the exact PR head SHA, falling back to github.sha");
  }
  const lines = master.split(/\r?\n/);
  let currentJob = "";
  for (let index = 0; index < lines.length; index++) {
    if (/^  [a-zA-Z0-9_-]+:\s*$/.test(lines[index])) currentJob = lines[index].trim().slice(0, -1);
    if (lines[index].includes("uses: actions/checkout")) {
      const checkoutBlock = lines.slice(index, index + 6).join("\n");
      if (currentJob === "public-p0" || currentJob === "browser-smoke") {
        if (!checkoutBlock.includes("github.event.pull_request.head.sha || github.sha")) failures.push(currentJob + " must checkout the exact candidate SHA while targeting the trusted Staging Preview origin");
      } else if (!checkoutBlock.includes("github.event.pull_request.head.sha || github.sha")) {
        failures.push(currentJob + " must checkout the exact PR head SHA");
      }
    }
  }
}

const complete = blockers.length === 0 && failures.length === 0;
if (process.env.GITHUB_OUTPUT) {
  appendFileSync(process.env.GITHUB_OUTPUT, "complete=" + String(complete) + "\n");
}

if (failures.length) {
  for (const message of failures) console.error("FAIL " + message);
  console.error("WORKFLOW CONSOLIDATION CONTRACT INVALID");
  process.exitCode = 1;
} else if (blockers.length) {
  for (const message of blockers) console.error("BLOCKED " + message);
  console.error("WORKFLOW CONSOLIDATION NOT COMPLETE");
  process.exitCode = 1;
} else {
  console.log("WORKFLOW CONSOLIDATION PASS");
}
