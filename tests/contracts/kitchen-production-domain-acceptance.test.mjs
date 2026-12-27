// Rebased onto current Staging; test is a read-only source/contract assertion.
import test from "node:test";
import assert from "node:assert/strict";
import { readFile, readdir } from "node:fs/promises";
import { existsSync } from "node:fs";

const migration = await readFile("supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql", "utf8");
const dispatch = await readFile("supabase/migrations/20261023180455_kds_pos_deferred_dispatch.sql", "utf8");
const contract = await readFile("tests/contracts/kitchen-kds-offline-contract.test.mjs", "utf8");
const runner = await readFile("tests/staging/kds-pos-stock-positive.mjs", "utf8");
const workflow = await readFile(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const workflows = await readdir(".github/workflows");

test("KDS source migration remains the canonical applied version with tenant and branch scope", () => {
  assert.match(migration, /create or replace function public\.dlice_dispatch_kitchen_ticket/i);
  assert.match(migration, /tenant_id/);
  assert.match(migration, /branch_id/);
  assert.match(migration, /KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED/);
  assert.match(migration, /on conflict do nothing/i);
  assert.doesNotMatch(migration, /drop table|truncate/i);
});

test("paid POS/order dispatch remains idempotent and branch-scoped", () => {
  assert.match(migration, /new\.payment_status\s*=\s*'paid'/i);
  assert.match(dispatch, /deferrable initially deferred/i);
  assert.match(dispatch, /deferrable initially deferred/i);
  assert.match(migration, /on conflict do nothing/i);
  assert.match(contract, /KDS tickets are branch-scoped, source-linked, versioned and idempotent/);
  assert.match(contract, /order and POS events create KDS tickets without duplicating a source/i);
});

test("KDS positive-path runner is restricted to approved Staging identities and the consolidated workflow", () => {
  assert.match(runner, /STAGING_SUPABASE_URL/);
  assert.match(runner, /higoadrzxnhzbbwhdbmh/);
  assert.match(runner, /STAGING_CASHIER_USER_ID/);
  assert.match(runner, /STAGING_OWNER_USER_ID/);
  assert.match(runner, /serviceRoleHeaders/);
  assert.match(runner, /never creates Owner approvals/i);
  assert.match(runner, /finally/);
  assert.match(workflow, /kitchen-kds-offline-contract/);
  assert.equal(workflows.filter(name => /\.ya?ml$/i.test(name)).length, 1);
});

test("no duplicate timestamped KDS tenant-scope migration is introduced", () => {
  assert.equal(existsSync("supabase/migrations/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql"), false);
});
