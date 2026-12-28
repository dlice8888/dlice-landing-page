import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const contract = JSON.parse(readFileSync("docs/acceptance/18-domain-contract.json", "utf8"));
const expected = ["D01","D02","D03","D04","D05","D06","D07","D08","D09","D10","D11","D12","D13","D14","D15","D16","D17","D18"];
const layers = ["database","business_process","backend_api","integrations","security","ui","ux","performance"];
assert.equal(contract.schema_version, 1);
assert.equal(contract.domain_count, 18);
assert.deepEqual(contract.domains.map((d) => d.id), expected, "domain IDs must be complete, unique and ordered");
assert.equal(new Set(contract.domains.map((d) => d.name)).size, 18, "domain names must be unique");
for (const domain of contract.domains) {
  assert.ok(domain.name && domain.scope && domain.reference_process, domain.id + " metadata is incomplete");
  assert.deepEqual(domain.required_layers.map((x) => x.id), layers, domain.id + " layer matrix is incomplete");
  assert.ok(domain.required_layers.every((x) => x.required && x.evidence_required), domain.id + " cannot silently waive evidence");
  assert.equal(domain.status, "NOT_RUN", domain.id + " must not be pre-certified");
}
assert.ok(contract.pass_rule.includes("SKIPPED/NOT_RUN/BLOCKED never count as PASS"));
console.log("PASS 18-domain acceptance contract: 18 unique domains × 8 evidence-required layers; all initial statuses NOT_RUN.");
