import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const master = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const e6Start = master.indexOf("  authenticated-e6:");
const e6End = master.indexOf("  legacy-contract-path-filter:", e6Start);
const e6Job = master.slice(e6Start, e6End);
const procurementStart = master.indexOf("  procurement-positive-e2e:");
const procurementEnd = master.indexOf("  acceptance-summary:", procurementStart);
const procurement = master.slice(procurementStart, procurementEnd);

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

const cashierAccessStart = master.indexOf("  cashier-access-verification:");
const cashierAccessEnd = master.indexOf("  cashier-pos-e6:", cashierAccessStart);
const cashierAccessJob = master.slice(cashierAccessStart, cashierAccessEnd);
const cashierPosStart = master.indexOf("  cashier-pos-e6:");
const cashierPosEnd = master.indexOf("  procurement-positive-e2e:", cashierPosStart);
const cashierPosJob = master.slice(cashierPosStart, cashierPosEnd);

test("existing-user Cashier access and POS E6 have separate explicit confirmations", () => {
  assert.match(master, /confirm_staging_access_verification:[\\s\\S]{0,180}required:\\s*true[\\s\\S]{0,80}default:\\s*false/);
  assert.match(master, /confirm_staging_pos_mutations:[\\s\\S]{0,180}required:\\s*true[\\s\\S]{0,80}default:\\s*false/);
  assert.ok(cashierAccessJob.includes("inputs.confirm_staging_access_verification == true"));
  assert.ok(cashierAccessJob.includes("environment: staging"));
  assert.ok(cashierPosJob.includes("inputs.confirm_staging_pos_mutations == true"));
  assert.ok(cashierPosJob.includes("needs.cashier-access-verification.result == 'success'"));
  assert.ok(cashierPosJob.includes("needs.workflow-consolidation.outputs.complete == 'true'"));
  assert.ok(cashierPosJob.includes("needs.migration-reconciliation.outputs.e6_ready == 'true'"));
});

test("Procurement positive-path mutations remain manual-only and explicitly confirmed", () => {
  assert.doesNotMatch(procurement, /github\.event_name == 'schedule'/);
  assert.ok(procurement.includes("github.event_name == 'workflow_dispatch'"));
  assert.match(master, /confirm_staging_procurement_mutations:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  assert.match(procurement, /github\.ref == 'refs\/heads\/staging'[\s\S]{0,100}github\.event_name == 'workflow_dispatch'[\s\S]{0,120}inputs\.confirm_staging_procurement_mutations == true/);
  assert.match(procurement, /^\s+environment:\s*staging\s*$/m);
  assert.doesNotMatch(procurement, /github\.event_name == 'push'/);
  assert.doesNotMatch(procurement, /github\.event_name == 'schedule'/);
});
