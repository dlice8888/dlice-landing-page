import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const edge = readFileSync(new URL('../../supabase/functions/dlice-orders/index.ts', import.meta.url), 'utf8');
const migration = readFileSync(new URL('../../supabase/migrations/20261220151259_atomic_warehouse_create_audit.sql', import.meta.url), 'utf8');
const start = edge.indexOf('if (action === "erp-create-warehouse")');
const end = edge.indexOf('if (action === "erp-list-integrations")', start);
const handler = edge.slice(start, end);

test('warehouse Edge action calls the atomic audit RPC instead of direct table insert', () => {
  assert.ok(start >= 0 && end > start);
  assert.match(handler, /admin\.rpc\("erp_create_warehouse_with_audit"/);
  assert.doesNotMatch(handler, /admin\.from\("warehouses"\)\.insert/);
  assert.match(handler, /audit_recorded/);
});

test('warehouse audit RPC derives tenant and commits audit with warehouse', () => {
  assert.match(migration, /select b\.tenant_id[\s\S]*?from public\.branches b[\s\S]*?for share/i);
  assert.match(migration, /tenant_owner_or_admin_required/);
  assert.match(migration, /insert into public\.admin_audit_logs/i);
  assert.match(migration, /security invoker/i);
  assert.match(migration, /from public, anon, authenticated/i);
});
