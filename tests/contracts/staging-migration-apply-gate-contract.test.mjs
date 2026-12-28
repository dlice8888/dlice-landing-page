import test from "node:test";
import assert from "node:assert/strict";
import { readFile, readdir } from "node:fs/promises";

const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");

test("exactly one standalone master workflow remains", async () => {
  const files = (await readdir(new URL("../../.github/workflows/", import.meta.url))).filter((name) => name.endsWith(".yml") || name.endsWith(".yaml")).sort();
  assert.deepEqual(files, ["dlice-master-staging-acceptance.yml"]);
});

test("hosted migration apply is explicit, Staging-only, and exact-set gated", () => {
  assert.match(workflow, /confirm_hosted_migration_apply:[\s\S]*?default: false/);
  assert.match(workflow, /needs: \[quality-contracts, mutation-policy, disposable-migration-replay, backup-restore, branch-concurrency\]/);
  assert.match(workflow, /CONFIRM_HOSTED_MIGRATION_APPLY/);
  assert.match(workflow, /source_count.*184/);
  assert.match(workflow, /source_count.*185/);
  assert.match(workflow, /source_count.*186/);
  assert.match(workflow, /applied_count.*180/);
  assert.match(workflow, /expected_pending_versions=\(20261129170000 20261223160000 20261224120000 20261227162100\)/);
  assert.match(workflow, /expected_pending_versions=\(20261129170000 20261223160000 20261224120000 20261227162100 20261228120000\)/);
  assert.match(workflow, /expected_pending_versions=\(20261129170000 20261223160000 20261224120000 20261227162100 20261228120000 20261228130000\)/);
  assert.doesNotMatch(workflow, /20261228190000/);
  assert.match(workflow, /20261129170000[\s\S]*20261223160000[\s\S]*20261224120000[\s\S]*20261227162100[\s\S]*20261228120000[\s\S]*20261228130000/);
  assert.match(workflow, /supabase db push --dry-run --remote/);
  assert.match(workflow, /supabase db push --yes --remote/);
  assert.match(workflow, /Post-apply Staging migration history is not identical to source/);
  assert.match(workflow, /supabase test db --db-url "\$LOCAL_DB_URL"/);
  assert.match(workflow, /POS fulfillment schema prerequisite/);
  assert.match(workflow, /e6_ready=true/);
});

test("read-only P01-P15 runs after migration reconciliation while authenticated E6 still waits for parity", () => {
  const job = workflow.slice(workflow.indexOf("  tenant-isolation:"), workflow.indexOf("  migration-reconciliation:"));
  assert.match(job, /needs: \[quality-contracts, mutation-policy, migration-reconciliation\]/);
  assert.match(job, /inputs\.confirm_read_only_reconciliation == true/);
  assert.match(job, /needs\.migration-reconciliation\.result == 'success'/);
  assert.doesNotMatch(job, /needs\.migration-reconciliation\.outputs\.e6_ready == 'true'/);
  assert.match(workflow, /authenticated-e6:[\s\S]*?needs\.migration-reconciliation\.outputs\.e6_ready == 'true'/);
});

test("release migration set excludes unapproved POS and OIDC candidates", () => {
  const start = workflow.indexOf("required_versions=(");
  const end = workflow.indexOf(")", start);
  const required = workflow.slice(start, end);
  assert.match(required, /20261124121124/);
  assert.match(required, /20261129171431/);
  assert.doesNotMatch(required, /20261129180000|20261130121101|20261130121102|20261130121103|20261216005000|20261228190000/);
});
