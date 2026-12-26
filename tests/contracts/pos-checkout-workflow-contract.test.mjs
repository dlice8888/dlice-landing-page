import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
function block(id,next){const s=workflow.indexOf("  "+id+":");assert.ok(s>=0,"missing "+id);const e=next?workflow.indexOf("  "+next+":",s+1):workflow.length;assert.ok(e>s);return workflow.slice(s,e);}
const access=block("cashier-access-verification","cashier-pos-e6");
const e6=block("cashier-pos-e6","procurement-positive-e2e");
test("POS Cashier access and E6 are separate manual-only Staging jobs",()=>{
 for(const b of [access,e6]){assert.match(b,/github\.ref == 'refs\/heads\/staging'/);assert.match(b,/github\.event_name == 'workflow_dispatch'/);assert.match(b,/environment:\s*staging/);assert.doesNotMatch(b,/github\.event_name == 'push'|github\.event_name == 'pull_request'/);}
 assert.match(access,/confirm_staging_access_verification/);
 assert.match(access,/inputs\.confirm_staging_access_verification == true/);
 assert.match(e6,/confirm_staging_pos_mutations/);
 assert.match(e6,/inputs\.confirm_staging_pos_mutations == true/);
});
test("Cashier POS E6 uses existing identities and never provisions users",()=>{
 assert.match(access,/STAGING_OWNER_USER_ID/);
 assert.match(access,/STAGING_CASHIER_USER_ID/);
 assert.match(e6,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
 assert.match(e6,/kds-pos-stock-positive\.mjs/);
 assert.doesNotMatch(e6,/create user|grant membership|insert into public\.tenant_memberships/i);
});
