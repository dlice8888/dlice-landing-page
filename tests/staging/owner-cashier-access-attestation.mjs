#!/usr/bin/env node
/**
 * Explicit Platform Owner attestation for the designated existing Staging Cashier.
 * Calls the Owner-only ERP action; no Auth identities or branch assignments are created.
 */
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { tokenForExistingUser, revokeLocalSession } from "../runtime/staging-passwordless-auth.mjs";

const base=(process.env.STAGING_SUPABASE_URL||"").replace(/\/$/,"");
const publicKey=process.env.STAGING_SUPABASE_PUBLIC_KEY;
const serviceRoleKey=process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const ownerUserId=process.env.STAGING_OWNER_USER_ID;
const cashierUserId=process.env.STAGING_CASHIER_USER_ID;
const expectedUrl="https://higoadrzxnhzbbwhdbmh.supabase.co";
const edgeUrl=new URL(`${base}/functions/v1/dlice-orders`);
let ownerSession=null;
const evidence={schema_version:1,result:"RUNNING",project_ref:"higoadrzxnhzbbwhdbmh",target_user_id:null,tenant_id:null,branch_id:null,changed:null,verified:null};

async function rows(table,filters){
 const url=new URL(`${base}/rest/v1/${table}`);
 for(const [k,v] of Object.entries(filters))url.searchParams.set(k,v);
 const response=await fetch(url,{headers:{apikey:serviceRoleKey,authorization:`Bearer ${serviceRoleKey}`,accept:"application/json"},signal:AbortSignal.timeout(20000)});
 const body=await response.json().catch(()=>[]);
 assert.equal(response.ok,true,`Read ${table} failed HTTP ${response.status}`);
 assert.ok(Array.isArray(body),`Read ${table} returned invalid data`);
 return body;
}
async function main(){
 assert.equal(process.env.CONFIRM_STAGING_MUTATIONS,"true","Staging mutation confirmation is required.");
 assert.equal(base,expectedUrl,"Refusing to act outside approved Staging.");
 assert.match(ownerUserId||"",/^[0-9a-f-]{36}$/i);
 assert.match(cashierUserId||"",/^[0-9a-f-]{36}$/i);
 assert.notEqual(ownerUserId,cashierUserId);
 evidence.target_user_id=cashierUserId.slice(0,8)+"…"+cashierUserId.slice(-4);
 ownerSession=await tokenForExistingUser({baseUrl:base,publicKey,serviceRoleKey,userId:ownerUserId});
 const authResponse=await fetch(`${base}/auth/v1/user`,{headers:{apikey:publicKey,authorization:`Bearer ${ownerSession.accessToken}`},signal:AbortSignal.timeout(20000)});
 const owner=await authResponse.json().catch(()=>({}));
 assert.equal(authResponse.ok,true,"Owner authentication failed.");
 assert.equal(owner.id,ownerUserId,"Authenticated Owner identity mismatch.");
 assert.equal(owner.app_metadata?.platform_owner,true,"Only Platform Owner may attest Cashier access.");

 const memberships=await rows("tenant_memberships",{select:"id,tenant_id,role,permissions,status",user_id:`eq.${cashierUserId}`,status:"eq.active"});
 assert.equal(memberships.length,1,"Designated Cashier must have exactly one active tenant membership.");
 const membership=memberships[0];
 const assignments=await rows("branch_assignments",{select:"id,branch_id,job_position_id,employment_status,starts_on,ends_on,branches!inner(tenant_id,status),job_positions!inner(code,is_active,default_permissions)",user_id:`eq.${cashierUserId}`,employment_status:"eq.active"});
 const today=new Date().toISOString().slice(0,10);
 const effective=assignments.filter(a=>a.starts_on<=today&&(!a.ends_on||a.ends_on>=today)&&a.branches?.tenant_id===membership.tenant_id&&a.branches?.status==="active"&&a.job_positions?.code==="cashier"&&a.job_positions?.is_active===true&&JSON.stringify(a.job_positions?.default_permissions)==='["pos"]');
 assert.equal(effective.length,1,"Exactly one effective Cashier/POS assignment in the member's tenant is required.");
 const branchId=effective[0].branch_id;
 evidence.tenant_id=membership.tenant_id.slice(0,8)+"…"+membership.tenant_id.slice(-4);
 evidence.branch_id=branchId.slice(0,8)+"…"+branchId.slice(-4);
 const response=await fetch(edgeUrl,{method:"POST",headers:{apikey:publicKey,authorization:`Bearer ${ownerSession.accessToken}`,"content-type":"application/json"},body:JSON.stringify({action:"erp-set-tenant-cashier-access",user_id:cashierUserId,branch_id:branchId}),signal:AbortSignal.timeout(30000)});
 const result=await response.json().catch(()=>({}));
 assert.equal(response.status,200,`Owner Cashier attestation failed HTTP ${response.status}: ${result?.error||result?.message||"unknown"}`);
 assert.equal(result.ok,true,"Owner Cashier attestation did not return ok.");
 assert.equal(result.cashier_access?.tenant_id,membership.tenant_id,"Attested tenant mismatch.");
 assert.equal(result.cashier_access?.branch_id,branchId,"Attested branch mismatch.");
 assert.equal(result.cashier_access?.user_id,cashierUserId,"Attested Cashier identity mismatch.");
 assert.equal(result.cashier_access?.verified,true,"Owner attestation must return verified=true.");
 evidence.result="PASS"; evidence.changed=result.cashier_access.changed===true; evidence.verified=true; evidence.completed_at=new Date().toISOString();
 await mkdir(resolve("artifacts"),{recursive:true});
 await writeFile(resolve("artifacts/cashier-owner-attestation-evidence.json"),JSON.stringify(evidence,null,2)+"\\n");
 console.log(JSON.stringify({result:"PASS",changed:evidence.changed,verified:true,tenant_id:"masked",branch_id:"masked",cashier_user_id:"masked"}));
}
try{await main();}catch(error){evidence.result="FAIL";evidence.error=String(error?.message||error).slice(0,400);evidence.completed_at=new Date().toISOString();await mkdir(resolve("artifacts"),{recursive:true});await writeFile(resolve("artifacts/cashier-owner-attestation-evidence.json"),JSON.stringify(evidence,null,2)+"\\n").catch(()=>{});throw error;}finally{if(ownerSession?.accessToken){try{await revokeLocalSession({baseUrl:base,publicKey,accessToken:ownerSession.accessToken});}catch{}}}
