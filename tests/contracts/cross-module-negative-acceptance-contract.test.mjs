import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const probe=await readFile("tests/runtime/dlice-tenant-jwt-isolation.mjs","utf8");
const edge=await readFile("supabase/functions/dlice-orders/index.ts","utf8");
function block(id,next){const s=workflow.indexOf("  "+id+":");assert.ok(s>=0,"missing job "+id);const e=next?workflow.indexOf("  "+next+":",s+1):workflow.length;assert.ok(e>s);return workflow.slice(s,e);}
const tenant=block("tenant-isolation","migration-reconciliation");
test("P01-P15 executes only by trusted Staging manual dispatch",()=>{
 assert.match(tenant,/github\.ref == 'refs\/heads\/staging'/);
 assert.match(tenant,/github\.event_name == 'workflow_dispatch'/);
 assert.match(tenant,/environment:\s*staging/);
 assert.match(tenant,/tests\/runtime\/dlice-tenant-jwt-isolation\.mjs/);
 assert.doesNotMatch(tenant,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);
});
test("P01-P15 remains read-only with both release gates closed",()=>{
 assert.match(probe,/No fixture repair, membership grant, branch assignment, or business-row mutation/);
 assert.doesNotMatch(probe,/insert\(|update\(|delete\(/i);
 assert.match(edge,/const TENANT_ISOLATION_RELEASED = false;/);
 assert.match(edge,/const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
 assert.match(probe,/STAGING_IT_must_have_no_operational_profile/);
 assert.match(probe,/STAGING_IT_must_have_zero_memberships_and_branch_assignments/);
});


test("Finance settlement listing disambiguates payment settlement item embedding by the legacy settlement FK",()=>{
 assert.match(edge,/payment_settlement_items!payment_settlement_items_settlement_id_fkey\(id,payment_record_id,pos_sale_id,amount_idr\)/);
});
