import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");

test("migration reconciliation is manual and Staging-only; apply is a separate false-by-default confirmation", () => {
  for (const value of [
    "workflow_dispatch:",
    "confirm_read_only_reconciliation:",
    "confirm_hosted_migration_apply:",
    "default: false",
    "github.ref == 'refs/heads/staging'",
    "environment: staging",
    "https://higoadrzxnhzbbwhdbmh.supabase.co",
    "SUPABASE_ACCESS_TOKEN",
    "SUPABASE_DB_PASSWORD",
    "supabase migration list --remote",
  ]) assert.ok(workflow.includes(value), "missing Staging migration guard: " + value);
  const job = workflow.slice(workflow.indexOf("  migration-reconciliation:"), workflow.indexOf("  backup-restore:"));
  assert.match(job, /needs: \[quality-contracts, mutation-policy, disposable-migration-replay, backup-restore, branch-concurrency\]/);
  assert.match(job, /inputs\.confirm_read_only_reconciliation == true/);
  assert.match(job, /if \[\[ "\$CONFIRM_HOSTED_MIGRATION_APPLY" == "true" \]\]/);
  assert.match(job, /supabase db push --dry-run --remote/);
  assert.match(job, /supabase db push --yes --remote/);
  assert.doesNotMatch(job, /supabase migration repair|supabase migration up/);
  assert.doesNotMatch(job, /INSERT\s+INTO\s+supabase_migrations\.schema_migrations|UPDATE\s+supabase_migrations\.schema_migrations|DELETE\s+FROM\s+supabase_migrations\.schema_migrations/i);
});

test("canonical migration inventory is dynamic and E6 unlocks only after source/remote parity", () => {
  for (const value of [
    '"${source_count}" == "${applied_count}"',
    '"${pending_count}" == "0"',
    '"${remote_only_count}" == "0"',
    '"${missing_required_count}" == "0"',
    '"$source_count" != "184"',
    '"$source_count" != "185"',
    '"$source_count" != "186"',
    "20261124121124",
    "20261129133000",
    "20261129171431",
    "20261129170000",
    "20261222144721",
    "20261227162100",
    "20261223160000",
    "20261224120000",
    "20261228120000",
    "20261228130000",
    "blocked-required-source-migrations-missing",
    "blocked-source-remote-history-divergence",
    "e6_ready=false",
    "e6_ready=true",
    "Hosted migration apply executed:",
  ]) assert.ok(workflow.includes(value), "missing migration reconciliation assertion: " + value);
  assert.match(jobBlock(workflow), /source_count/);
  const requiredStart = workflow.indexOf("required_versions=(");
  const requiredEnd = workflow.indexOf(")", requiredStart);
  const required = workflow.slice(requiredStart, requiredEnd);
  assert.doesNotMatch(required, /20261129180000|20261130121101|20261130121102|20261130121103|20261216005000|20261228190000/);
  assert.match(required, /20261124121124/);
  assert.match(required, /20261129171431/);
});

test("migration list evidence is retained as a sanitized workflow artifact", () => {
  assert.match(workflow, /staging-migrations-readonly\.txt/);
  assert.match(workflow, /staging-migration-history-reconciliation-/);
  assert.match(workflow, /retention-days: 30/);
});

function jobBlock(source) {
  const start = source.indexOf("  migration-reconciliation:");
  const end = source.indexOf("  backup-restore:", start);
  return source.slice(start, end);
}
