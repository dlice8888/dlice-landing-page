import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge=readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const migration=readFileSync(new URL("../../supabase/migrations/20261206070601_pos_sale_fulfillment_transition_atomic.sql",import.meta.url),"utf8");
const e2e=readFileSync(new URL("../../tests/staging/kds-pos-stock-positive.mjs",import.meta.url),"utf8");

test("POS fulfillment transition action is permission- and branch-scoped",()=>{
 assert.match(edge,/"erp-transition-pos-fulfillment": "pos"/);
 assert.match(edge,/action === "erp-transition-pos-fulfillment"/);
 assert.match(edge,/if\(!hasPerm\("pos"\)&&!hasPerm\("orders"\)\)/);
 assert.match(edge,/if\(!await branchAccess\(branchId\)\)/);
 assert.match(edge,/admin\.rpc\("pos_transition_sale_fulfillment_atomic"/);
});

test("fulfillment transition RPC is idempotent, optimistic-lock protected and service-role only",()=>{
 assert.match(migration,/security invoker/i);
 assert.match(migration,/POS_FULFILLMENT_SERVICE_ROLE_REQUIRED/);
 assert.match(migration,/pos_actor_can_access_branch/);
 assert.match(migration,/POS_FULFILLMENT_VERSION_CONFLICT/);
 assert.match(migration,/POS_FULFILLMENT_IDEMPOTENCY_COLLISION/);
 assert.match(migration,/payload_fingerprint/);
 assert.match(migration,/revoke all on function public\.pos_transition_sale_fulfillment_atomic[\s\S]*from public,anon,authenticated/);
});

test("fulfillment and order states are separate, monotonic and order-type aware",()=>{
 assert.match(migration,/when 'accepted' then 'confirmed'/);
 assert.match(migration,/when 'preparing' then 'preparing'/);
 assert.match(migration,/when 'ready' then case when v_row\.order_type='delivery' then 'waiting_for_courier' else 'ready_for_pickup' end/);
 assert.match(migration,/when 'dispatched' then 'in_delivery'/);
 assert.match(migration,/when 'fulfilled' then 'completed'/);
 assert.match(migration,/v_row\.order_type='delivery'/);
 assert.match(migration,/v_row\.order_type<>'delivery'/);
 assert.match(migration,/insert into public\.pos_sale_fulfillment_events/);
 assert.match(migration,/insert into public\.admin_audit_logs/);
});

test("staging E6 test completes fulfillment and reconciles its event and audit history",()=>{
 assert.match(e2e,/erp-transition-pos-fulfillment/);
 assert.match(e2e,/\["accepted", "confirmed"\]/);
 assert.match(e2e,/\["fulfilled", "completed"\]/);
 assert.match(e2e,/event_count: fulfillmentEvents\.length/);
 assert.match(e2e,/audit_event_count: fulfillmentAudit\.length/);
});
