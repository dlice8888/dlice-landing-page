import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const sql=await readFile(new URL("../../supabase/migrations/20261129104925_20261129153000_refund_request_atomic.sql",import.meta.url),"utf8");
test("refund request migration persists scoped idempotency and rejects payload reuse",()=>{
 assert.match(sql,/add column if not exists idempotency_key text/i);
 assert.match(sql,/payload_fingerprint text/i);
 assert.match(sql,/unique index if not exists refund_records_request_idempotency_idx/i);
 assert.match(sql,/REFUND_IDEMPOTENCY_PAYLOAD_MISMATCH/);
 assert.match(sql,/new\.idempotency_key is distinct from old\.idempotency_key/i);
 assert.match(sql,/new\.payload_fingerprint is distinct from old\.payload_fingerprint/i);
});
test("refund request supports exactly order, payment record or POS sale with paid-source checks",()=>{
 for(const type of ["order","payment_record","pos_sale"])assert.ok(sql.includes("'"+type+"'"));
 assert.match(sql,/payment_status in \('paid','partially_refunded'\)/i);
 assert.match(sql,/p\.status in \('paid','refunded'\)/i);
 assert.match(sql,/REFUND_SOURCE_BRANCH_MISMATCH/);
 assert.match(sql,/REFUND_AMOUNT_EXCEEDS_REMAINING_BALANCE/);
});
test("refund request is tenant/branch authorized and service-role only",()=>{
 assert.match(sql,/pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/i);
 assert.match(sql,/auth\.jwt\(\)->>'role',\s*''\)\s*<>\s*'service_role'/i);
 assert.match(sql,/revoke all on function public\.erp_create_refund_request_atomic[\s\S]*from public,anon,authenticated/i);
 assert.match(sql,/grant execute on function public\.erp_create_refund_request_atomic[\s\S]*to service_role/i);
});
test("refund request automatically uses the existing refund approval trigger",()=>{
 assert.match(sql,/insert into public\.refund_records/i);
 assert.doesNotMatch(sql,/create trigger enqueue_refund_approval/i);
});

test("refund request remaining balance uses verified payments and keeps order-level allocation separate",()=>{
 assert.match(sql,/sum\(p\.amount_idr\)[\s\S]*p\.status in \('paid','refunded'\)/i);
 assert.match(sql,/case when p_source_type='payment_record' then v_payment_id else null end/i);
 assert.match(sql,/v_payment_remaining/i);
 assert.match(sql,/v_order_remaining/i);
 assert.match(sql,/refund_exceeds_remaining_balance/i);
});

test("refund cannot become processed without approval, independent settlement actor and provider reference",()=>{
 assert.match(sql,/refund_initial_status_must_be_requested/i);
 assert.match(sql,/refund_approval_required/i);
 assert.match(sql,/new\.processed_by=new\.requested_by/i);
 assert.match(sql,/new\.processed_by=new\.reviewed_by/i);
 assert.match(sql,/external_reference/i);
 assert.match(sql,/refund_processor_separation_of_duties_or_provider_reference_required/i);
});
