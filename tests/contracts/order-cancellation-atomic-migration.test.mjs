import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const sql=await readFile(new URL("../../supabase/migrations/20261129150000_order_cancellation_atomic.sql",import.meta.url),"utf8");
test("cancellation migration persists tenant/branch scoped idempotency and optimistic version",()=>{
 assert.match(sql,/unique\s*\(tenant_id,\s*actor_user_id,\s*idempotency_key\)/i);
 assert.match(sql,/payload_fingerprint\s+text/i);
 assert.match(sql,/ORDER_CANCEL_IDEMPOTENCY_PAYLOAD_MISMATCH/);
 assert.match(sql,/ORDER_CANCEL_STALE_VERSION/);
 assert.match(sql,/state_version\s*=\s*v_new_version/i);
});
test("paid cancellation requests refund without falsely marking payment refunded",()=>{
 assert.match(sql,/insert into public\.refund_records/i);
 assert.match(sql,/status='paid'/i);
 assert.match(sql,/refundStatus.*refund_requested/s);
 assert.doesNotMatch(sql,/set payment_status\s*=\s*'refunded'/i);
});
test("cancellation releases active reservations and writes timeline plus audit in same transaction",()=>{
 assert.match(sql,/update public\.order_reservations[\s\S]*status='released'/i);
 assert.match(sql,/insert into public\.order_status_history/i);
 assert.match(sql,/insert into public\.admin_audit_logs/i);
 assert.match(sql,/begin;/i);assert.match(sql,/commit;/i);
});
test("cancellation RPC is server-only with tenant and branch authorization",()=>{
 assert.match(sql,/pos_actor_can_access_branch\(\s*p_actor_user_id,\s*p_tenant_id,\s*p_branch_id\s*\)/i);
 assert.match(sql,/auth\.jwt\(\)->>'role'\) <> 'service_role'/i);
 assert.match(sql,/revoke all on function public\.cancel_order_with_compensations[\s\S]*from public,anon,authenticated/i);
 assert.match(sql,/grant execute on function public\.cancel_order_with_compensations[\s\S]*to service_role/i);
});
