import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const migration=await readFile(new URL("../../supabase/migrations/20261129150000_order_cancellation_atomic.sql",import.meta.url),"utf8");
test("staff cancellation validates finance permission, branch and expected version before atomic RPC",()=>{
 const start=edge.indexOf('if (action === "erp-cancel-order")'),end=edge.indexOf('if (action === "erp-list-refunds")',start);
 assert.ok(start>=0&&end>start);const block=edge.slice(start,end);
 assert.match(block,/hasPerm\("finance"\)/);assert.match(block,/branchAccess\(branchId\)/);
 assert.match(block,/order\.state_version!==expectedVersion/);
 assert.match(block,/admin\.rpc\("cancel_order_with_compensations"/);
 assert.doesNotMatch(block,/admin\.from\("orders"\)\.update/);
});
test("Edge cancellation RPC args match the versioned SQL signature",()=>{
 const fn=migration.match(/create or replace function public\.cancel_order_with_compensations\(([\s\S]*?)\) returns jsonb/i);
 assert.ok(fn);for(const arg of ["p_tenant_id uuid","p_branch_id uuid","p_order_id uuid","p_actor_user_id uuid","p_tracking_token text","p_reason text","p_idempotency_key text","p_expected_version integer"])assert.ok(fn[1].includes(arg),arg);
 assert.match(edge,/p_expected_version:expectedVersion/);
});
