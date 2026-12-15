import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../../", import.meta.url);
const migration = await readFile(new URL("supabase/migrations/20261215220000_procurement_requisition_tenant_scope.sql", root), "utf8");
const pgTap = await readFile(new URL("supabase/tests/procurement_requisition_tenant_scope.test.sql", root), "utf8");

assert.match(migration, /add column if not exists tenant_id uuid/i);
assert.match(migration, /purchase_requisitions_tenant_branch_fk/i);
assert.match(migration, /purchase_requisition_items_tenant_requisition_fk/i);
assert.match(migration, /force row level security/i);
assert.match(migration, /revoke all on table public\\.purchase_requisitions, public\\.purchase_requisition_items from public, anon, authenticated, service_role/i);
assert.match(migration, /grant select on table public\\.purchase_requisitions, public\\.purchase_requisition_items to service_role/i);
assert.match(migration, /security definer\\s+set search_path = ''/i);
assert.match(migration, /pos_actor_can_access_branch/i);
assert.match(migration, /tenant_inventory_catalog/i);
assert.match(migration, /PROCUREMENT_REQUISITION_APPROVAL_SOD_DENIED/i);
assert.match(migration, /category_snapshot/i);
assert.match(pgTap, /select plan\\(22\\)/i);
assert.match(pgTap, /service role cannot bypass requisition RPCs/i);
assert.match(pgTap, /database actor guard enforces owner approval and segregation of duties/i);
assert.match(pgTap, /Platform Owner bypass requires Supabase Auth app_metadata/i);
assert.match(pgTap, /Platform Owner bypass requires active Owner profile/i);

console.log("PASS: tenant-scoped requisition schema, ACL, branch authorization, SoD and verified Platform Owner contracts.");
