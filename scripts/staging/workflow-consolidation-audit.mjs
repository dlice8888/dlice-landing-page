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
    "permissions:",
    "concurrency:",
    "acceptance-summary:",
    "confirm_staging_mutations:",
    "quality-contracts:",
    "tenant-isolation:",
    "migration-reconciliation:",
    "authenticated-e6:",
  ]) {
    if (!master.includes(required)) failures.push("Master workflow is missing required control: " + required);
  }
  if (!/confirm_staging_mutations:[\s\S]{0,240}?default:\s*false/.test(master)) {
    failures.push("Mutation confirmation must be a required boolean defaulting to false");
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
  for (const message of blockers) console.log("BLOCKED " + message);
  console.log("WORKFLOW CONSOLIDATION NOT COMPLETE");
} else {
  console.log("WORKFLOW CONSOLIDATION PASS");
}
