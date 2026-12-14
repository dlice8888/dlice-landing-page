import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync("supabase/migrations/20261215190000_inventory_bin_transfer_lifecycle.sql", "utf8");
const edge = readFileSync("supabase/functions/inventory-operations/index.ts", "utf8");

test("transfer schema models tenant-scoped source and destination bins", () => {
  assert.match(migration, /create table if not exists public\.inventory_bin_transfers/i);
  assert.match(migration, /source_branch_id uuid not null/i);
  assert.match(migration, /destination_branch_id uuid not null/i);
  assert.match(migration, /foreign key\(source_warehouse_id,source_bin_id\)/i);
  assert.match(migration, /foreign key\(destination_warehouse_id,destination_bin_id\)/i);
});

test("transfer lifecycle is constrained to explicit states", () => {
  for (const state of ["draft", "approved", "picked", "shipped", "received", "reconciled"]) {
    assert.ok(migration.includes("'" + state + "'"));
  }
  assert.match(migration, /inventory_transition_bin_transfer/i);
  assert.match(migration, /where e\.transfer_id=p_transfer_id and e\.to_status=v_next/i);
});

test("all stock deltas flow through immutable inventory ledger RPC", () => {
  assert.match(migration, /public\.inventory_post_stock_ledger\(/i);
  assert.match(migration, /'available','reservation',-v_item\.quantity/i);
  assert.match(migration, /'reserved','transfer_out',-v_item\.quantity/i);
  assert.match(migration, /'in_transit','transfer_in',v_item\.quantity/i);
  assert.match(migration, /'available','transfer_in',v_item\.quantity/i);
  assert.doesNotMatch(migration, /insert into public\.inventory_stock_ledger/i);
});

test("maker checker approval and both branch scopes are enforced in SQL", () => {
  assert.match(migration, /p_actor_user_id=v_transfer\.requested_by/i);
  assert.match(migration, /INVENTORY_TRANSFER_APPROVAL_SOD_DENIED/i);
  assert.match(migration, /pos_actor_can_access_branch\(p_actor_user_id,v_transfer\.tenant_id,v_transfer\.source_branch_id\)/i);
  assert.match(migration, /pos_actor_can_access_branch\(p_actor_user_id,v_transfer\.tenant_id,v_transfer\.destination_branch_id\)/i);
});

test("RPCs are service-role-only and transfer tables are read-only to service_role", () => {
  assert.match(migration, /grant execute on function public\.inventory_create_bin_transfer[\s\S]*?to service_role/i);
  assert.match(migration, /grant execute on function public\.inventory_transition_bin_transfer[\s\S]*?to service_role/i);
  assert.match(migration, /grant select on public\.inventory_bin_transfers,public\.inventory_bin_transfer_items,public\.inventory_bin_transfer_events[\s\S]*?to service_role/i);
  assert.match(migration, /revoke all on public\.inventory_bin_transfers,public\.inventory_bin_transfer_items,public\.inventory_bin_transfer_events[\s\S]*?from public,anon,authenticated,service_role/i);
});

test("transfer events are append-only", () => {
  assert.match(migration, /inventory_bin_transfer_events_reject_mutation/i);
  assert.match(migration, /before update or delete on public\.inventory_bin_transfer_events/i);
  assert.match(migration, /revoke all on public\.inventory_bin_transfers,public\.inventory_bin_transfer_items,public\.inventory_bin_transfer_events[\s\S]*?from public,anon,authenticated,service_role/i);
});

test("Edge transfer creation authenticates destination branch and validates items", () => {
  assert.match(edge, /action === "create-bin-transfer"/);
  assert.match(edge, /authorizeBranch\(actor, tenantId, destinationBranchId\)/);
  assert.match(edge, /inventory_create_bin_transfer/);
});

test("Edge transfer transitions re-check destination branch authorization", () => {
  assert.match(edge, /action === "transition-bin-transfer"/);
  assert.match(edge, /authorizeBranch\(actor, tenantId, transfer\.destination_branch_id\)/);
  assert.match(edge, /inventory_transition_bin_transfer/);
});
