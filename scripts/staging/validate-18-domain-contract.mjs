import { existsSync, readFileSync, readdirSync } from "node:fs";
import assert from "node:assert/strict";

const contract = JSON.parse(readFileSync("docs/acceptance/18-domain-contract.json", "utf8"));
const expected = ["D01","D02","D03","D04","D05","D06","D07","D08","D09","D10","D11","D12","D13","D14","D15","D16","D17","D18"];
const layers = ["database","business_process","backend_api","integrations","security","ui","ux","performance"];
assert.equal(contract.schema_version, 1);
assert.equal(contract.domain_count, 18);
assert.equal(contract.workflow_job_inventory.length, 40, "all existing workflow jobs must be inventoried");
assert.equal(new Set(contract.workflow_job_inventory).size, contract.workflow_job_inventory.length, "workflow job inventory must be unique");
assert.deepEqual(contract.domains.map((d) => d.id), expected, "domain IDs must be complete, unique and ordered");
assert.equal(new Set(contract.domains.map((d) => d.name)).size, 18, "domain names must be unique");
for (const domain of contract.domains) {
  assert.ok(domain.name && domain.scope && domain.reference_process, domain.id + " metadata is incomplete");
  assert.deepEqual(domain.required_layers.map((x) => x.id), layers, domain.id + " layer matrix is incomplete");
  assert.ok(domain.required_layers.every((x) => x.required && x.evidence_required), domain.id + " cannot silently waive evidence");
  assert.ok(domain.required_layers.every((x) => Array.isArray(x.job_ids) && x.job_ids.every((id) => typeof id === "string" && id.length > 0)), domain.id + " job mapping must be explicit, even when empty");
  for (const layer of domain.required_layers) {
    assert.ok(Array.isArray(layer.check_ids || []) && (layer.check_ids || []).every(id => typeof id === "string" && id.length > 0), domain.id + " " + layer.id + " check IDs must be explicit strings");
    if (layer.check_ids?.length) {
      assert.ok(["ui","ux","security"].includes(layer.id), domain.id + " check IDs are reserved for UI/UX and security subchecks");
      assert.ok(layer.job_ids.includes("browser-smoke"), domain.id + " UI/UX check IDs must map to the browser-smoke job");
    }
  }
  assert.equal(domain.status, "NOT_RUN", domain.id + " must not be pre-certified");
}
assert.ok(Array.isArray(contract.test_inventory), "test inventory must be explicit");
assert.equal(contract.test_inventory.length, 263, "all discovered repository test files must be inventoried");
assert.equal(new Set(contract.test_inventory.map(test => test.path)).size, contract.test_inventory.length, "test inventory paths must be unique");
const knownDomainIds = new Set(expected);
const knownLayerIds = new Set(layers);
const knownJobIds = new Set(contract.workflow_job_inventory);
for (const test of contract.test_inventory) {
  assert.ok(test.path && typeof test.path === "string", "test path is required");
  assert.ok(test.domain_ids?.length && test.domain_ids.every(id => knownDomainIds.has(id)), test.path + " must map to valid domains");
  assert.ok(test.layer_ids?.length && test.layer_ids.every(id => knownLayerIds.has(id)), test.path + " must map to valid layers");
  assert.ok(Array.isArray(test.execution_job_ids), test.path + " execution job mapping must be explicit");
  assert.ok(test.execution_job_ids.every(id => knownJobIds.has(id)), test.path + " references an unknown execution job");
  assert.equal(test.execution_state, test.execution_job_ids.length ? "WIRED" : "NOT_WIRED", test.path + " execution state must match its job mapping");
  assert.ok(existsSync(test.path), test.path + " must exist in the candidate repository");
}
function walkFiles(directory) {
  if (!existsSync(directory)) return [];
  return readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
    const path = `${directory}/${entry.name}`;
    return entry.isDirectory() ? walkFiles(path) : [path];
  });
}
const discoveredTests = [...walkFiles("tests"), ...walkFiles("supabase/functions")]
  .filter(path => /^tests\/.*\.(test|spec)\.[cm]?[jt]sx?$/.test(path) || /^supabase\/functions\/.*_test\.ts$/.test(path))
  .sort();
assert.deepEqual(contract.test_inventory.map(test => test.path).sort(), discoveredTests, "test inventory must include every discovered test file exactly once");
const wiredTests = contract.test_inventory.filter(test => test.execution_state === "WIRED");
assert.ok(wiredTests.every(test => test.execution_job_ids.length > 0), "wired test inventory must have an execution job");
assert.equal(contract.test_inventory.filter(test => test.execution_state === "NOT_WIRED").length, 0, "all discovered tests must be wired into the Staging quality suite");
assert.ok(contract.test_inventory.every(test => test.execution_job_ids.includes("quality-contracts")), "every discovered test must execute under the master quality job");
assert.ok(contract.pass_rule.includes("SKIPPED/NOT_RUN/BLOCKED never count as PASS"));
const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const qualitySuite = readFileSync(".github/actions/quality-suite/action.yml", "utf8");
assert.match(workflow, /uses: \.\/\.github\/actions\/quality-suite/, "master quality job must execute the consolidated quality suite");
for (const test of contract.test_inventory) {
  if (test.path.startsWith("tests/contracts/")) {
    assert.ok(qualitySuite.includes("node --test tests/contracts/*.test.mjs"), test.path + " must be included by the contract-test glob");
  } else {
    assert.ok(qualitySuite.includes(test.path), test.path + " must be explicitly executed by the quality suite");
  }
}
const actualJobIds = [...workflow.matchAll(/^  ([a-zA-Z0-9_-]+):\s*$/gm)]
  .map(match => match[1])
  .filter(id => !["workflow_dispatch","push","pull_request","schedule"].includes(id) && id !== "acceptance-summary")
  .sort();
assert.deepEqual(actualJobIds, [...contract.workflow_job_inventory].sort(), "workflow job inventory must exactly match all non-summary jobs");
const workflowLines = workflow.split(String.fromCharCode(10)).map(line => line.trimEnd());
const jobsSectionStart = workflowLines.findIndex(line => line === "jobs:");
assert.ok(jobsSectionStart >= 0, "workflow must declare jobs");
const jobStarts = [];
for (let i = jobsSectionStart + 1; i < workflowLines.length; i++) {
  if (/^  [a-zA-Z0-9_-]+:$/.test(workflowLines[i])) jobStarts.push(i);
}
const dependencyGraph = {};
for (let index = 0; index < jobStarts.length; index++) {
  const start = jobStarts[index];
  const end = jobStarts[index + 1] ?? workflowLines.length;
  const jobId = workflowLines[start].trim().slice(0, -1);
  const block = workflowLines.slice(start, end);
  const needsIndex = block.findIndex(line => /^    needs:/.test(line));
  const dependencies = [];
  if (needsIndex >= 0) {
    const inline = block[needsIndex].slice("    needs:".length).trim();
    if (inline.startsWith("[") && inline.endsWith("]")) {
      dependencies.push(...inline.slice(1, -1).split(",").map(value => value.trim().replace(/^['"]|['"]$/g, "")).filter(Boolean));
    } else if (inline) {
      dependencies.push(inline.replace(/^['"]|['"]$/g, ""));
    } else {
      for (let cursor = needsIndex + 1; cursor < block.length && /^      - /.test(block[cursor]); cursor++) {
        dependencies.push(block[cursor].trim().slice(2).replace(/^['"]|['"]$/g, ""));
      }
    }
  }
  dependencyGraph[jobId] = dependencies;
}
for (const [jobId, dependencies] of Object.entries(dependencyGraph)) {
  for (const dependency of dependencies) assert.ok(dependencyGraph[dependency], jobId + " references missing dependency " + dependency);
  assert.ok(!dependencies.includes(jobId), jobId + " cannot depend on itself");
}
const visiting = new Set();
const visited = new Set();
function assertAcyclic(jobId, path = []) {
  assert.ok(!visiting.has(jobId), "workflow dependency cycle: " + [...path, jobId].join(" -> "));
  if (visited.has(jobId)) return;
  visiting.add(jobId);
  for (const dependency of dependencyGraph[jobId]) assertAcyclic(dependency, [...path, jobId]);
  visiting.delete(jobId);
  visited.add(jobId);
}
for (const jobId of Object.keys(dependencyGraph)) assertAcyclic(jobId);
for (const jobId of contract.workflow_job_inventory) {
  assert.match(workflow, new RegExp("^  " + jobId + ":\\s*$", "m"), "workflow job is missing: " + jobId);
}
const mappedJobs = new Set(contract.domains.flatMap(domain => domain.required_layers.flatMap(layer => layer.job_ids)));
assert.deepEqual(contract.unmapped_workflow_jobs, [], "every inventoried workflow job must map to at least one domain/layer");
assert.deepEqual(contract.workflow_job_inventory.filter(jobId => !mappedJobs.has(jobId)), [], "workflow jobs may not be orphaned from the dashboard");
const gapRegisterPath = "docs/acceptance/18-domain-gap-register.md";
assert.ok(existsSync(gapRegisterPath), "the 19-cell domain gap register and critical process gap must exist");
const gapRegister = readFileSync(gapRegisterPath, "utf8");
const unmappedCells = contract.domains.flatMap(domain => domain.required_layers
  .filter(layer => layer.job_ids.length === 0)
  .map(layer => domain.id + ":" + layer.id));
const registerRows = [...gapRegister.matchAll(/^\| (D\d{2}) [^|]+ \| `([^`]+)` \| (P[0-2]) \| ([^|]+) \| ([^|]+) \| `(NOT_BUILT|IN_PROGRESS|PASS|BLOCKED)` \|$/gm)];
const registeredCells = registerRows.map(match => match[1] + ":" + match[2]);
assert.equal(registerRows.length, unmappedCells.length, "every unmapped domain-layer cell must have exactly one gap-register row");
assert.equal(new Set(registeredCells).size, registeredCells.length, "gap-register domain-layer rows must be unique");
assert.deepEqual([...registeredCells].sort(), [...unmappedCells].sort(), "gap register must match the contract unmapped cells exactly");
assert.ok(registerRows.every(match => match[4].trim().length > 0 && match[5].trim().length > 0), "each domain-layer gap must have an accountable role and acceptance evidence");
assert.ok(registerRows.every(match => match[6] === "NOT_BUILT"), "unimplemented domain-layer gaps cannot be marked PASS");
assert.match(gapRegister, /20th acceptance item — Cookies reseller end-to-end process/);
assert.match(gapRegister, /exactly 4 approved ecer prices/);
assert.match(gapRegister, /exactly 28 reseller quantity tiers/);
assert.match(gapRegister, /immutable order-item price snapshot/);
assert.match(gapRegister, /Failure, skipped, blocked, and missing-artifact outcomes remain non-PASS/);
const mappedLayers = contract.domains.reduce((n, domain) => n + domain.required_layers.filter(layer => layer.job_ids.length > 0).length, 0);
console.log(`PASS 18-domain acceptance contract: 18 domains × 8 layers; ${contract.workflow_job_inventory.length}/40 workflow jobs mapped; ${mappedLayers}/144 layers have direct job evidence; initial statuses NOT_RUN.`);
