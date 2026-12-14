import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync("supabase/migrations/20261215200000_inventory_replenishment_request.sql", "utf8");
const edge = readFileSync("supabase/functions/inventory-operations/index.ts", "utf8");

test("replenishment request snapshots the live suggestion rather than trusting client quantities", () => {
  assert.match(migration, /from public\.inventory_replenishment_suggestions s/i);
  assert.match(migration, /s\.suggested_replenishment_quantity_base>0/i);
  assert.match(migration, /v_suggestion\.suggested_replenishment_quantity_base/i);
  assert.match(migration, /select i\.unit into v_unit from public\.inventory_items/i);
});

test("request RPC enforces tenant, branch, membership and inventory permission", () => {
  assert.match(migration, /pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/i);
  assert.match(migration, /public\.tenant_memberships tm/i);
  assert.match(migration, /INVENTORY_PERMISSION_REQUIRED/i);
});

test("request idempotency and one-open-request-per-policy are database enforced", () => {
  assert.match(migration, /inventory_replenishment_request_idempotency_uq/i);
  assert.match(migration, /inventory_replenishment_one_open_request_per_policy/i);
  assert.match(migration, /INVENTORY_REPLENISHMENT_IDEMPOTENCY_MISMATCH/i);
  assert.match(migration, /INVENTORY_REPLENISHMENT_OPEN_REQUEST_EXISTS/i);
});

test("request is advisory and does not create procurement orders or post stock", () => {
  assert.doesNotMatch(migration, /insert into public\.purchase_orders/i);
  assert.doesNotMatch(migration, /insert into public\.inventory_stock_ledger/i);
  assert.match(migration, /not a purchase requisition or PO/i);
});

test("request tables are service-read-only and RPC is service-role-only", () => {
  assert.match(migration, /grant select on public\.inventory_replenishment_requests,public\.inventory_replenishment_request_events to service_role/i);
  assert.match(migration, /revoke all on public\.inventory_replenishment_requests,public\.inventory_replenishment_request_events[\s\S]*?from public,anon,authenticated,service_role/i);
  assert.match(migration, /grant execute on function public\.inventory_create_replenishment_request[\s\S]*?to service_role/i);
});

test("Edge exposes authenticated create and list actions", () => {
  assert.match(edge, /action === "create-replenishment-request"/);
  assert.match(edge, /inventory_create_replenishment_request/);
  assert.match(edge, /action === "list-replenishment-requests"/);
  assert.match(edge, /authorizeBranch\(actor, tenantId, branchId\)/);
});
