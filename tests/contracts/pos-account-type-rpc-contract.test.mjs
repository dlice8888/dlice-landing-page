import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  "supabase/migrations/20261212164649_20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc.sql",
  "utf8",
);
const adapter = readFileSync("src/supabase-pos-workflow-adapter.mjs", "utf8");

test("server-only ACL forward migration revokes existing and future direct client grants", () => {
  assert.match(migration, /ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public\s+REVOKE ALL PRIVILEGES ON TABLES FROM anon, authenticated/i);
  assert.match(migration, /REVOKE ALL PRIVILEGES ON TABLE[\s\S]*?public\.warehouses[\s\S]*?FROM anon, authenticated/i);
  for (const table of [
    "backup_restore_runs", "branch_settings", "integration_connections", "integration_outbox",
    "inventory_waste_events", "kitchen_ticket_items", "kitchen_tickets", "offline_sync_receipts",
    "order_stock_consumptions", "pos_idempotency_requests", "product_modifiers",
    "recipe_substitutions", "shift_handover_records", "tenant_invites", "tenant_memberships",
    "tenants", "warehouses",
  ]) assert.match(migration, new RegExp("public\\." + table + "\\b"));
});

test("POS tenant account type RPC is membership scoped and least privilege", () => {
  assert.match(migration, /create or replace function public\.pos_resolve_tenant_account_type/i);
  assert.match(migration, /security definer/i);
  assert.match(migration, /set search_path = pg_catalog, public, auth/i);
  assert.match(migration, /auth\.uid\(\)/);
  assert.match(migration, /tm\.user_id = v_user_id[\s\S]*?tm\.status = 'active'/);
  assert.match(migration, /platform_owner/);
  assert.match(migration, /revoke all privileges on function public\.pos_resolve_tenant_account_type\(uuid\)[\s\S]*?from public, anon, authenticated, service_role/i);
  assert.match(migration, /grant execute on function public\.pos_resolve_tenant_account_type\(uuid\)\s+to authenticated/i);
});

test("POS browser adapter resolves account type only through the scoped RPC", () => {
  assert.match(adapter, /db\.rpc\("pos_resolve_tenant_account_type",\{p_tenant_id:/);
  assert.doesNotMatch(adapter, /db\.from\(["']tenants["']\)/);
});
