import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const block=(start,end)=>{const i=edge.indexOf(start);assert.notEqual(i,-1,"missing "+start);const j=edge.indexOf(end,i+start.length);assert.notEqual(j,-1,"missing boundary "+end);return edge.slice(i,j);};
test("T03 shift open and close call atomic RPCs instead of direct table writes",()=>{const open=block('if (action === "erp-open-shift")','if (action === "erp-close-shift")');const close=block('if (action === "erp-close-shift")','if (action === "erp-record-cash-movement")');assert.match(open,/admin\.rpc\("pos_open_shift_atomic"/);assert.doesNotMatch(open,/\.from\("pos_shifts"\)\.insert/);assert.match(close,/admin\.rpc\("pos_close_shift_atomic"/);assert.doesNotMatch(close,/\.from\("pos_shifts"\)\.update/);});
test("T08 cash movement and reconciliation pass server actor, tenant, branch and shift",()=>{const movement=block('if (action === "erp-record-cash-movement")','if (action === "erp-reconcile-cash-drawer")');const reconcile=block('if (action === "erp-reconcile-cash-drawer")','if (action === "erp-create-pos-sale")');for(const token of ["pos_record_cash_movement_atomic","p_actor_user_id:actor.user.id","p_tenant_id:branch.tenant_id","p_branch_id:branchId","p_shift_id:shiftId"])assert.ok(movement.includes(token));for(const token of ["pos_reconcile_cash_drawer_atomic","p_actor_user_id:actor.user.id","p_tenant_id:branch.tenant_id","p_branch_id:branchId","p_shift_id:shiftId"])assert.ok(reconcile.includes(token));});

test("POS checkout requires caller idempotency and persists immutable receipt before success",()=>{
 const sale=block('if (action === "erp-create-pos-sale")','if (action === "erp-list-kitchen-tickets")');
 assert.match(sale,/const idempotencyKey=safeText\(body\.idempotency_key,120\)/);
 assert.match(sale,/idempotencyKey\.length<8/);
 assert.doesNotMatch(sale,/idempotencyKey\s*\|\|\s*crypto\.randomUUID/);
 // The atomic RPC commits the tender; the follow-up read is branch-scoped and read-only.
 assert.match(sale,/admin\.rpc\("erp_get_pos_receipt"/);
 assert.match(sale,/receiptResult\.data\?\.receipt_id/);
 assert.match(sale,/receipt=receiptResult\.data/);
 assert.match(sale,/POS_IMMUTABLE_RECEIPT_REQUIRED/);
 assert.doesNotMatch(sale,/admin\.rpc\("pos_record_tender_atomic"/);
});
