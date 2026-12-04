import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/staging-p0-http.yml", "utf8");
const triggers = workflow.slice(0, workflow.indexOf("permissions:"));

test("P0 QA bootstrap is manual-only; no push or scheduled provisioning path exists", () => {
  assert.match(triggers, /^  workflow_dispatch:/m);
  assert.doesNotMatch(triggers, /^  (?:push|schedule|pull_request|pull_request_target):/m);
  assert.match(workflow, /confirm_staging_mutations:\s*\n\s+description:[^\n]*\n\s+required:\s*true\n\s+type:\s*boolean\n\s+default:\s*false/);
  assert.match(workflow, /if:\s*\$\{\{\s*github\.ref\s*==\s*'refs\/heads\/staging'\s*&&\s*github\.event_name\s*==\s*'workflow_dispatch'\s*&&\s*inputs\.confirm_staging_mutations\s*==\s*true\s*\}\}/);
  assert.match(workflow, /^\s+environment:\s*staging\s*$/m);
});

test("QA identity bootstrap cannot run unless the explicit staging confirmation gate passes", () => {
  assert.match(workflow, /Provision disposable QA identities through Owner-only actions/);
  assert.match(workflow, /node tests\/staging\/bootstrap-qa-accounts\.mjs/);
  const job = workflow.slice(workflow.indexOf("  p0-http:"), workflow.indexOf("\n  ", workflow.indexOf("  p0-http:") + 10));
  assert.match(job, /inputs\.confirm_staging_mutations\s*==\s*true/);
});
