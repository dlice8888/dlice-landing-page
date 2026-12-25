import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const e6Start = master.indexOf("  authenticated-e6:");
const e6End = master.indexOf("  acceptance-summary:", e6Start);
const e6Job = master.slice(e6Start, e6End);
const procurement = readFileSync(".github/workflows/staging-procurement-positive-e2e.yml", "utf8");

test("inlined authenticated E6 permits mutations only after explicit manual Staging confirmation", () => {
  assert.ok(e6Start >= 0 && e6End > e6Start);
  assert.match(master, /confirm_staging_mutations:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  assert.match(e6Job, /github\.ref == 'refs\/heads\/staging'[\s\S]{0,100}github\.event_name == 'workflow_dispatch'[\s\S]{0,120}inputs\.confirm_staging_mutations == true/);
  assert.ok(e6Job.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(e6Job.includes("needs.migration-reconciliation.outputs.e6_ready == 'true'"));
  assert.match(e6Job, /^\s+environment:\s*staging\s*$/m);
  assert.doesNotMatch(e6Job, /^\s{2}push:/m);
  assert.doesNotMatch(e6Job, /github\.event_name == 'schedule'/);
});

test("Procurement positive-path mutations remain manual-only and explicitly confirmed", () => {
  assert.doesNotMatch(procurement, /^\s{2}schedule:/m);
  assert.match(procurement, /^\s{2}workflow_dispatch:/m);
  assert.match(procurement, /confirm_staging_mutations:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  assert.match(procurement, /github\.ref == 'refs\/heads\/staging'[\s\S]{0,100}github\.event_name == 'workflow_dispatch'[\s\S]{0,100}inputs\.confirm_staging_mutations == true/);
  assert.match(procurement, /^\s+environment:\s*staging\s*$/m);
  assert.doesNotMatch(procurement, /^\s{2}push:/m);
  assert.doesNotMatch(procurement, /github\.event_name == 'schedule'/);
});
