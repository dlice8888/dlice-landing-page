import { readFileSync } from "node:fs";

const workflowPath = ".github/workflows/dlice-master-staging-acceptance.yml";
const master = readFileSync(workflowPath, "utf8");
const failures = [];
const pass = (message) => console.log("PASS " + message);
const fail = (message) => failures.push(message);

function jobBlock(id) {
  const start = master.indexOf("  " + id + ":");
  if (start < 0) {
    fail("master workflow missing job " + id);
    return "";
  }
  const tail = master.slice(start + 1);
  const next = tail.search(/^  [a-zA-Z0-9_-]+:\s*$/m);
  return next < 0 ? tail : tail.slice(0, next + 1);
}

const triggerMatch = master.match(/^on:\s*\r?\n([\s\S]*?)(?=^permissions:)/m);
if (!triggerMatch) {
  fail("master workflow trigger block is missing");
} else {
  const triggers = triggerMatch[1];
  for (const trigger of ["workflow_dispatch:", "pull_request:", "push:", "schedule:"]) {
    if (!triggers.includes(trigger)) fail("master workflow is missing trigger " + trigger);
  }
  if (!/cron:\s*"37 2 \* \* \*"/.test(triggers)) fail("daily policy-only schedule is missing or changed");
  else pass("master retains manual, PR, push and daily policy-only schedule triggers");
}

if (!/^permissions:\s*\r?\n  contents:\s*read\s*$/m.test(master)) {
  fail("master top-level permissions must be contents: read only");
} else {
  pass("master top-level permissions are contents: read only");
}

const policy = jobBlock("mutation-policy");
if (!policy.includes("github.event_name == 'schedule'") ||
    !policy.includes("github.ref == 'refs/heads/staging'") ||
    !policy.includes("github.base_ref == 'staging'")) {
  fail("mutation-policy audit must run on schedule, Staging pushes and Staging PRs");
}
if (!policy.includes("node scripts/staging/mutation-policy-audit.mjs")) fail("mutation-policy job does not run the master policy audit");
if (/secrets\.|id-token:\s*write|environment:\s*staging/.test(policy)) fail("mutation-policy audit job must not receive secrets, OIDC or Staging environment");
else pass("mutation-policy audit is read-only and has no Staging credentials");

const filter = jobBlock("legacy-contract-path-filter");
if (/secrets\.|environment:\s*staging|id-token:\s*write/.test(filter)) fail("path filter must not receive secrets, OIDC or Staging environment");
if (!filter.includes('"$EVENT_NAME" == "push" && "$REF_NAME" == "refs/heads/staging"') ||
    !filter.includes('owner_runtime=true')) fail("Owner runtime credentials must be restricted to trusted Staging pushes");
if (!filter.includes('"$EVENT_NAME" == "workflow_dispatch"') ||
    !filter.includes("p0_public=true") || !filter.includes("p0_browser=true")) {
  fail("P0 public/browser jobs must be manual-dispatch or trusted-push only, never PR");
}
if (!filter.includes('"$EVENT_NAME" == "pull_request" && "$BASE_REF" == "staging"') ||
    !filter.includes("cors_probes=true")) fail("read-only CORS probes must retain the Staging PR acceptance path");
else pass("path filter keeps credentials off PRs and confines protected runtime probes");

const tenant = jobBlock("tenant-isolation");
if (!tenant.includes("github.ref == 'refs/heads/staging'") ||
    !tenant.includes("github.event_name == 'workflow_dispatch'") ||
    !tenant.includes("environment: staging") ||
    /refs\/heads\/(?:chore|fix|test)\//.test(tenant)) {
  fail("P01-P15 must remain manual-only on trusted Staging with protected environment");
} else {
  pass("P01-P15 is manual-only on trusted Staging");
}

const migration = jobBlock("migration-reconciliation");
const applyInputStart = master.indexOf("      confirm_hosted_migration_apply:");
const applyInputEnd = master.indexOf("      confirm_staging_mutations:", applyInputStart);
const applyInputBlock = applyInputStart >= 0 && applyInputEnd > applyInputStart ? master.slice(applyInputStart, applyInputEnd) : "";
if (!migration.includes("github.event_name == 'workflow_dispatch'") ||
    !migration.includes("inputs.confirm_read_only_reconciliation == true") ||
    !migration.includes("inputs.confirm_hosted_migration_apply") ||
    !migration.includes("supabase migration list --remote") ||
    !migration.includes("supabase db push --include-all --dry-run --remote") ||
    !migration.includes("supabase db push --include-all --yes --remote") ||
    !migration.includes('if [[ "$CONFIRM_HOSTED_MIGRATION_APPLY" == "true" ]]') ||
    !migration.includes("needs: [quality-contracts, mutation-policy, disposable-migration-replay, backup-restore, branch-concurrency]") ||
    !migration.includes("20261129170000") ||
    !migration.includes("20261223160000") ||
    !migration.includes("20261224120000") ||
    !migration.includes("20261227162100") ||
    !migration.includes("20261228120000") ||
    !applyInputBlock.includes("required: true") ||
    !applyInputBlock.includes("default: false") ||
    migration.includes("supabase migration repair") ||
    migration.includes("supabase migration up") ||
    migration.includes("INSERT INTO supabase_migrations.schema_migrations") ||
    migration.includes("UPDATE supabase_migrations.schema_migrations") ||
    migration.includes("DELETE FROM supabase_migrations.schema_migrations")) {
  fail("hosted migration apply must be manual Staging-only, separately confirmed, exact-set gated, and preflight dependent");
} else {
  pass("migration apply is explicit and Staging-only; exact pending set is applied only after replay, backup/restore and concurrency PASS");
}

const e6 = jobBlock("authenticated-e6");
const e6Prerequisites = [
  "github.ref == 'refs/heads/staging'",
  "github.event_name == 'workflow_dispatch'",
  "inputs.confirm_staging_mutations == true",
  "needs.quality-contracts.result == 'success'",
  "needs.mutation-policy.result == 'success'",
  "needs.backup-restore.result == 'success'",
  "needs.branch-concurrency.result == 'success'",
  "needs.public-p0.result == 'success'",
  "needs.browser-smoke.result == 'success'",
  "needs.cors-probes.result == 'success'",
  "needs.workflow-consolidation.outputs.complete == 'true'",
  "needs.tenant-isolation.outputs.acceptance_status == 'success'",
  "needs.migration-reconciliation.outputs.e6_ready == 'true'",
];
for (const item of e6Prerequisites) if (!e6.includes(item)) fail("authenticated E6 is missing prerequisite: " + item);
if (!/confirm_staging_mutations:[\s\S]{0,240}?required:\s*true[\s\S]{0,120}?default:\s*false/.test(master)) {
  fail("authenticated E6 confirmation must be required and default false");
}
if (e6.includes("STAGING_TEST_BRANCH_A") || e6.includes("STAGING_TEST_BRANCH_B")) {
  fail("authenticated E6 must not use cross-tenant test identity shortcuts");
} else {
  pass("authenticated E6 requires every release prerequisite and explicit false-by-default confirmation");
}

const mutationJobs = [
  ["procurement-positive-e2e", "confirm_staging_procurement_mutations"],
  ["cashier-pos-e6", "confirm_staging_pos_mutations"],
  ["owner-import", "confirm_owner_price_import"],
  ["resolver-boundaries", "confirm_reseller_price_boundaries"],
  ["authenticated-reseller-e6", "confirm_reseller_e6_mutations"],
  ["cookies-reseller-order", "confirm_cookies_order_mutations"],
  ["authenticated-reseller-order", "confirm_reseller_order_mutations"],
  ["provision-reseller-permission-fixture", "confirm_reseller_permission_fixture"],
  ["qa-finance-controller-provisioning", "confirm_qa_finance_controller_provisioning"],
  ["staging-it-identity-provisioning", "confirm_create_it_identity"],
  ["owner-auth-repair", "confirm_owner_auth_repair"],
  ["e6-fixture-cleanup", "confirm_e6_fixture_cleanup"],
];
for (const [id, input] of mutationJobs) {
  const block = jobBlock(id);
  for (const item of [
    "github.ref == 'refs/heads/staging'",
    "github.event_name == 'workflow_dispatch'",
    "inputs." + input + " == true",
    "needs.workflow-consolidation.outputs.complete == 'true'",
    "environment: staging",
  ]) {
    if (!block.includes(item)) fail(id + " is missing protected gate: " + item);
  }
  if (/github.event_name == 'push'/.test(block) || /github.event_name == 'schedule'/.test(block)) {
    fail(id + " must never run on push or schedule");
  }
}
if (mutationJobs.every(([id]) => jobBlock(id).includes("environment: staging"))) {
  pass("all positive-path and identity mutation jobs are manual Staging-only with dedicated confirmations");
}

const cleanup = readFileSync("scripts/qa/e6-fixture-cleanup.py", "utf8");
if (!cleanup.includes("Auth deletion is intentionally disabled") ||
    cleanup.indexOf("Auth deletion is intentionally disabled") > cleanup.indexOf("requests.delete(")) {
  fail("E6 fixture Auth deletion must remain disabled behind the fail-closed interlock");
} else {
  pass("E6 fixture cleanup remains fail-closed; no Auth accounts can be deleted");
}

if (failures.length) {
  for (const item of failures) console.error("FAIL " + item);
  process.exitCode = 1;
} else {
  console.log("MASTER MUTATION POLICY PASS: protected probes, explicit Staging-only mutation confirmations, exact-set migration apply after preflight, and no Production credentials.");
}
