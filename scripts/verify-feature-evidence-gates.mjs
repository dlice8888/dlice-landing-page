import fs from "node:fs";

const file = "docs/audit/FEATURE_ACCEPTANCE_EVIDENCE_MATRIX_20261129.json";
const fail = (message) => { console.error("FAIL:", message); process.exitCode = 1; };
const pass = (message) => console.log("PASS:", message);
const requiredGates = [
  "source_ui",
  "database_migration",
  "authentication_authorization_rls",
  "automated_tests",
  "integrated_workflow_authenticated_e2e",
  "reconciliation_audit_trail",
];
const allowed = new Set(["NOT_STARTED", "IN_PROGRESS", "VERIFIED", "BLOCKED", "NOT_APPLICABLE"]);
let matrix;
try { matrix = JSON.parse(fs.readFileSync(file, "utf8")); }
catch (error) { fail(`Cannot parse ${file}: ${error.message}`); process.exit(1); }
if (!Array.isArray(matrix.features) || matrix.features.length !== matrix.feature_count) {
  fail("feature_count must equal the number of feature rows");
}
const ids = new Set();
for (const feature of matrix.features ?? []) {
  if (!feature.feature_id || ids.has(feature.feature_id)) fail(`missing or duplicate Feature ID: ${feature.feature_id}`);
  ids.add(feature.feature_id);
  if (!feature.evidence || typeof feature.evidence !== "object") {
    fail(`${feature.feature_id}: evidence object missing`);
    continue;
  }
  for (const gate of requiredGates) {
    const evidence = feature.evidence[gate];
    if (!evidence || !allowed.has(evidence.status)) {
      fail(`${feature.feature_id}: invalid/missing gate ${gate}`);
      continue;
    }
    if (evidence.status === "VERIFIED") {
      if (!Array.isArray(evidence.references) || evidence.references.length === 0) {
        fail(`${feature.feature_id}: VERIFIED ${gate} has no evidence references`);
      }
      if (!/^([0-9a-f]{40}|[0-9a-f]{64})$/i.test(evidence.verified_commit ?? "")) {
        fail(`${feature.feature_id}: VERIFIED ${gate} has no exact commit SHA`);
      }
      if (!evidence.verified_at || Number.isNaN(Date.parse(evidence.verified_at))) {
        fail(`${feature.feature_id}: VERIFIED ${gate} has no valid verification timestamp`);
      }
    }
  }
  if (feature.completion_status === "DONE") {
    for (const gate of requiredGates) {
      if (feature.evidence?.[gate]?.status !== "VERIFIED") {
        fail(`${feature.feature_id}: DONE prohibited; ${gate} is not VERIFIED`);
      }
    }
  } else if (feature.completion_status !== "NOT_DONE") {
    fail(`${feature.feature_id}: completion_status must be DONE or NOT_DONE`);
  }
}
if (ids.size !== matrix.feature_count) fail("unique Feature ID count does not match feature_count");
if (Object.keys(matrix.gates ?? {}).length !== requiredGates.length ||
    requiredGates.some((gate) => !matrix.gates[gate])) {
  fail("matrix must define all six required evidence gates");
}
if (process.exitCode) process.exit(process.exitCode);
pass(`Six-gate evidence contract valid for ${ids.size} unique Feature IDs; DONE rows cannot bypass evidence.`);
