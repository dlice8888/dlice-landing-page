import { readFileSync } from "node:fs";

const files = {
  kds: ".github/workflows/staging-kds-pos-stock-positive-e2e.yml",
  procurement: ".github/workflows/staging-procurement-positive-e2e.yml",
  tenant: ".github/workflows/staging-tenant-isolation-acceptance.yml",
  audit: ".github/workflows/staging-mutation-policy-audit.yml",
};
const source = Object.fromEntries(Object.entries(files).map(([key, path]) => [key, readFileSync(path, "utf8")]));
const failures = [];
const pass = (message) => console.log("PASS " + message);
const fail = (message) => failures.push(message);

function triggerBlock(name, text) {
  const match = text.match(/^on:\s*\r?\n([\s\S]*?)(?=^permissions:)/m);
  if (!match) {
    fail(name + ": trigger block missing or malformed");
    return "";
  }
  return match[1];
}

function assertManualOnly(name, text) {
  const block = triggerBlock(name, text);
  if (!/^  workflow_dispatch:\s*$/m.test(block)) fail(name + ": workflow_dispatch trigger missing");
  if (/^  (push|schedule|pull_request|pull_request_target):/m.test(block)) fail(name + ": automatic or PR trigger is not allowed");
  else pass(name + ": manual-only trigger");
}

assertManualOnly("kds", source.kds);

function assertReadOnlyTenantCandidate(text) {
  if (!text.includes("  workflow_dispatch:")) fail("tenant: manual-only Staging trigger missing");
  if (/^  (push|schedule|pull_request|pull_request_target):/m.test(text)) fail("tenant: protected probes must not run automatically or from PR code");
  if (!text.includes("github.ref == 'refs/heads/staging'")) fail("tenant: protected probe job must be restricted to trusted Staging");
  if (text.includes("refs/heads/chore/") || text.includes("refs/heads/fix/") || text.includes("refs/heads/test/")) fail("tenant: candidate branches must not receive Staging secrets");
  if (!text.includes("environment: staging")) fail("tenant: protected staging Environment is required");
  if (!text.includes("cancel-in-progress: false")) fail("tenant: protected acceptance must not cancel in-flight evidence");
  if (/confirm_staging_mutations|run-procurement-positive-e2e/.test(text)) fail("tenant: read-only probe must not request or rely on mutation confirmation markers");
  else pass("tenant: protected P01-P15 is manual-only on trusted Staging with protected Environment");
}

function assertCandidateMutationGated(name, text) {
  const block = triggerBlock(name, text);
  if (!/^  workflow_dispatch:\s*$/m.test(block)) fail(name + ": manual Staging trigger missing");
  if (/^  (push|schedule|pull_request|pull_request_target):/m.test(block)) fail(name + ": only manual dispatch is allowed for positive-path mutations");
  if (!/confirm_staging_mutations:\s*[\s\S]{0,220}?required:\s*true[\s\S]{0,120}?type:\s*boolean[\s\S]{0,120}?default:\s*false/.test(text)) {
    fail(name + ": required boolean confirmation defaulting to false is missing");
  }
  const manualGate = /github\.ref\s*==\s*['"]refs\/heads\/staging['"][\s\S]{0,160}?github\.event_name\s*==\s*['"]workflow_dispatch['"][\s\S]{0,160}?inputs\.confirm_staging_mutations\s*==\s*true/.test(text);
  if (!manualGate) fail(name + ": job must require Staging ref, manual dispatch, and confirmation=true");
  if (!text.includes("https://higoadrzxnhzbbwhdbmh.supabase.co")) fail(name + ": fixed Staging project URL is missing");
  else pass(name + ": positive-path mutations require explicit manual Staging confirmation");
}

assertReadOnlyTenantCandidate(source.tenant);
assertCandidateMutationGated("procurement", source.procurement);

const auditTriggers = triggerBlock("audit", source.audit);
if (!/^  workflow_dispatch:\s*$/m.test(auditTriggers)) fail("audit: manual trigger missing");
if (!/^  schedule:\s*$/m.test(auditTriggers) || !/cron:\s*"37 2 \* \* \*"/.test(auditTriggers)) fail("audit: daily schedule missing");
else pass("audit: separate daily policy-only schedule");

function assertConfirmation(name, text) {
  if (!/confirm_staging_mutations:\s*[\s\S]{0,220}?required:\s*true[\s\S]{0,120}?type:\s*boolean[\s\S]{0,120}?default:\s*false/.test(text)) {
    fail(name + ": required boolean confirmation defaulting to false is missing");
  } else pass(name + ": explicit confirmation input is required");
  if (!/github\.ref\s*==\s*['"]refs\/heads\/staging['"]/.test(text)) fail(name + ": job is not restricted to staging ref");
  if (!/github\.event_name\s*==\s*['"]workflow_dispatch['"]/.test(text)) fail(name + ": job is not restricted to workflow_dispatch");
  if (!/inputs\.confirm_staging_mutations\s*==\s*true/.test(text)) fail(name + ": job does not require confirmation=true");
  if (/github\.event_name\s*==\s*['"]schedule['"]/.test(text)) fail(name + ": mutating job must not run on a schedule");
  if (/github\.event_name\s*==\s*['"]push['"]/.test(text)) fail(name + ": mutating job must not run on push");
  else pass(name + ": Staging dispatch requires confirmation=true; no push or schedule path is allowed");
}

assertConfirmation("kds", source.kds);
assertConfirmation("procurement", source.procurement);

if (!/github\.ref\s*==\s*['"]refs\/heads\/staging['"]/.test(source.tenant)) fail("tenant: acceptance job is not restricted to staging");
else pass("tenant: authenticated probes restricted to staging");

if (!/^permissions:\s*\r?\n  contents:\s*read\s*$/m.test(source.audit)) fail("audit: permissions must be contents: read only");
else pass("audit: contents: read only");
if (/id-token:\s*write|secrets\./.test(source.audit)) fail("audit: must not request OIDC token or reference repository secrets");
else pass("audit: no OIDC token, staging secrets, or workload credentials");
if (/^\s*environment:\s*staging\s*$/m.test(source.audit)) fail("audit: must not attach staging Environment");
else pass("audit: no staging Environment");

if (failures.length) {
  for (const item of failures) console.error("FAIL " + item);
  process.exitCode = 1;
} else {
  console.log("POLICY AUDIT PASS: KDS and procurement mutations are manual-only; protected P01-P15 is manual-only on trusted Staging; scheduled workflow is policy-only.");
}
