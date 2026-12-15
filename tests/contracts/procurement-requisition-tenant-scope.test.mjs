import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../../", import.meta.url);
const migration = await readFile(new URL("supabase/migrations/20261215220000_procurement_requisition_tenant_scope.sql", root), "utf8");
const ownerMigration = await readFile(new URL("supabase/migrations/20261215230000_procurement_platform_owner_scope.sql", root), "utf8");
const pgTap = await readFile(new URL("supabase/tests/procurement_requisition_tenant_scope.test.sql", root), "utf8");

assert.match(migration, /add column if not exists tenant_id uuid/i);
assert.match(migration, /purchase_requisitions_tenant_branch_fk/i);
assert.match(migration, /purchase_requisition_items_tenant_requisition_fk/i);
assert.match(migration, /force row level security/i);
assert.match(migration, /security definer\\s+set search_path = ''/i);
assert.match(migration, /pos_actor_can_access_branch/i);
assert.match(migration, /tenant_inventory_catalog/i);
assert.match(migration, /PROCUREMENT_REQUISITION_APPROVAL_SOD_DENIED/i);
assert.match(migration, /category_snapshot/i);
assert.match(ownerMigration, /join auth\\.users/i);
assert.match(ownerMigration, /raw_app_meta_data ->> 'platform_owner'/i);
assert.match(ownerMigration, /ap\\.role = 'owner'/i);
assert.match(ownerMigration, /ap\\.is_active = true/i);
assert.match(ownerMigration, /revoke all on function public\\.procurement_assert_requisition_actor/i);
assert.match(ownerMigration, /grant execute on function public\\.procurement_assert_requisition_actor/i);
assert.match(pgTap, /select plan\\(22\\)/i);
assert.match(pgTap, /service role cannot bypass requisition RPCs/i);
assert.match(pgTap, /database actor guard enforces owner approval and segregation of duties/i);
assert.match(pgTap, /Platform Owner bypass requires Supabase Auth app_metadata/i);
assert.match(pgTap, /Platform Owner bypass requires active Owner profile/i);
assert.match(pgTap, /only verified Platform Owner bypasses tenant branch membership scope/i);

console.log("PASS: tenant-scoped requisition schema, RPC ACL, branch authorization, SoD and verified Platform Owner contracts.");
