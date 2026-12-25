import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const workflowDir = ".github/workflows";
const workflowFiles = readdirSync(workflowDir)
  .filter((name) => /\\.ya?ml$/i.test(name))
  .sort();
const failures = [];

const fail = (message) => failures.push(message);
const pass = (message) => console.log("PASS " + message);

if (workflowFiles.length !== 1) {
  fail(`Expected exactly one workflow YAML in ${workflowDir}; found ${workflowFiles.length}: ${workflowFiles.join(", ")}`);
} else {
  pass("exactly one workflow YAML remains");
}

if (workflowFiles.length === 1 && workflowFiles[0] !== "dlice-master-staging-acceptance.yml") {
  fail("the sole workflow must be dlice-master-staging-acceptance.yml");
}

for (const name of workflowFiles) {
  const source = readFileSync(join(workflowDir, name), "utf8");
  if (/uses:\\s*\\.\\/\\.github\\/workflows\\//.test(source)) {
    fail(`${name}: reusable workflow YAML reference remains under .github/workflows`);
  }
}

if (workflowFiles.length === 1) {
  const master = readFileSync(join(workflowDir, workflowFiles[0]), "utf8");
  for (const required of [
    "workflow_dispatch:",
    "permissions:",
    "concurrency:",
    "acceptance-summary:",
    "confirm_staging_mutations:",
  ]) {
    if (!master.includes(required)) fail(`master workflow is missing required control: ${required}`);
  }
  if (!master.includes("confirm_staging_mutations:") || !/confirm_staging_mutations:[\\s\\S]{0,240}?default:\\s*false/.test(master)) {
    fail("mutation confirmation must be a required boolean defaulting to false");
  }
}

if (failures.length) {
  for (const message of failures) console.error("BLOCKED " + message);
  console.error("WORKFLOW CONSOLIDATION NOT COMPLETE");
  process.exitCode = 1;
} else {
  pass("no reusable workflow YAML references remain");
  console.log("WORKFLOW CONSOLIDATION PASS");
}
