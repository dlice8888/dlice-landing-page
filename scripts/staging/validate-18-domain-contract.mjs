import { readFileSync } from "node:fs";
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
  assert.equal(domain.status, "NOT_RUN", domain.id + " must not be pre-certified");
}
assert.ok(contract.pass_rule.includes("SKIPPED/NOT_RUN/BLOCKED never count as PASS"));
const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const actualJobIds = [...workflow.matchAll(/^  ([a-zA-Z0-9_-]+):\\s*$/gm)]
  .map(match => match[1])
  .filter(id => !["workflow_dispatch","push","pull_request","schedule"].includes(id) && id !== "acceptance-summary")
  .sort();
assert.deepEqual(actualJobIds, [...contract.workflow_job_inventory].sort(), "workflow job inventory must exactly match all non-summary jobs");
for (const jobId of contract.workflow_job_inventory) {
  assert.match(workflow, new RegExp("^  " + jobId + ":\\s*$", "m"), "workflow job is missing: " + jobId);
}
const mappedJobs = new Set(contract.domains.flatMap(domain => domain.required_layers.flatMap(layer => layer.job_ids)));
assert.deepEqual(contract.unmapped_workflow_jobs, [], "every inventoried workflow job must map to at least one domain/layer");
assert.deepEqual(contract.workflow_job_inventory.filter(jobId => !mappedJobs.has(jobId)), [], "workflow jobs may not be orphaned from the dashboard");
const mappedLayers = contract.domains.reduce((n, domain) => n + domain.required_layers.filter(layer => layer.job_ids.length > 0).length, 0);
console.log(`PASS 18-domain acceptance contract: 18 domains × 8 layers; ${contract.workflow_job_inventory.length}/40 workflow jobs mapped; ${mappedLayers}/144 layers have direct job evidence; initial statuses NOT_RUN.`);
