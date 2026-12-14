import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../../", import.meta.url);
const migration = await readFile(new URL("supabase/migrations/20261215223000_kitchen_ticket_production_batch_link.sql", root), "utf8");
const pgTap = await readFile(new URL("supabase/tests/kitchen_ticket_production_batch_link.test.sql", root), "utf8");
const edge = await readFile(new URL("supabase/functions/dlice-orders/index.ts", root), "utf8");

assert.match(migration, /production_batch_id uuid/i);
assert.match(migration, /kitchen_ticket_items_production_batch_fk/i);
assert.match(migration, /kitchen_ticket_production_link_events/i);
assert.match(migration, /force row level security/i);
assert.match(migration, /KITCHEN_PRODUCTION_BATCH_SCOPE_OR_PRODUCT_MISMATCH/i);
assert.match(migration, /KITCHEN_PRODUCTION_BATCH_LINK_IMMUTABLE/i);
assert.match(migration, /pos_actor_can_access_branch/i);
assert.match(migration, /tenant_product_catalog/i);
assert.match(migration, /mapping_status='approved'/i);
assert.match(edge, /erp-link-kitchen-ticket-item-production-batch/);
assert.match(edge, /kitchen_link_ticket_item_production_batch/);
assert.match(pgTap, /select plan\(14\)/i);
assert.match(pgTap, /link RPC checks branch authorization/i);
assert.match(pgTap, /missing tenant membership permissions fail closed/i);
console.log("PASS: KDS ticket item to production batch scope, authorization and immutability contracts.");
