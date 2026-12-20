#!/usr/bin/env node
/**
 * Read-only staging Cashier access acceptance.
 * It never creates, moves, deactivates, or reactivates assignments or business transactions.
 * Owner must have configured the active Cashier membership and POS-only permissions beforehand.
 */
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { tokenForExistingUser, revokeLocalSession } from "../runtime/staging-passwordless-auth.mjs";
import { serviceRoleHeaders } from "../runtime/supabase-api-key.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/$/, "");
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY;
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const ownerUserId = process.env.STAGING_OWNER_USER_ID;
const cashierUserId = process.env.STAGING_CASHIER_USER_ID;
const expectedUrl = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const edgeUrl = new URL(`${base}/functions/v1/dlice-orders`);
const today = new Date().toISOString().slice(0, 10);
const runStartedAt = new Date().toISOString();
const evidence = { schema_version: 1, result: "RUNNING", project_ref: "higoadrzxnhzbbwhdbmh", target_user_id: null,
  tenant_id: null, assigned_branch_id: null, same_tenant_unassigned_branch_id: null, foreign_tenant_branch_id: null,
  check_stage: "initialization", observed_counts: {}, access_checks: [], audit_events: [], started_at: runStartedAt };
let ownerSession = null;
let cashierSession = null;

function mask(value) { const s=String(value||""); return s.length>12?`${s.slice(0,8)}…${s.slice(-4)}`:s; }
function checkEnv() {
  const missing=["STAGING_SUPABASE_URL","STAGING_SUPABASE_PUBLIC_KEY","STAGING_SUPABASE_SERVICE_ROLE_KEY","STAGING_OWNER_USER_ID","STAGING_CASHIER_USER_ID"].filter(k=>!process.env[k]);
  assert.equal(missing.length,0,`Missing required staging variables: ${missing.join(", ")}`);
  assert.equal(base,expectedUrl,"Refusing to run outside the approved staging project.");
  assert.equal(edgeUrl.origin,expectedUrl,"Edge Function origin mismatch.");
  assert.match(ownerUserId,/^[0-9a-f-]{36}$/i); assert.match(cashierUserId,/^[0-9a-f-]{36}$/i);
  assert.notEqual(ownerUserId,cashierUserId);
}
async function rows(table,filters) {
  const url=new URL(`${base}/rest/v1/${table}`);
  for(const [k,v] of Object.entries(filters))url.searchParams.set(k,v);
  const response=await fetch(url,{headers:{...serviceRoleHeaders(serviceRoleKey),accept:"application/json"},signal:AbortSignal.timeout(20000)});
  const body=await response.json().catch(()=>[]);
  assert.equal(response.ok,true,`Read-only query ${table} failed HTTP ${response.status}`);
  assert.ok(Array.isArray(body),`Read-only query ${table} returned invalid data`);
  return body;
}
async function authUser(session) {
  const response=await fetch(`${base}/auth/v1/user`,{headers:{apikey:publicKey,authorization:`Bearer ${session.accessToken}`},signal:AbortSignal.timeout(20000)});
  const body=await response.json().catch(()=>({}));
  assert.equal(response.ok,true,`Auth user check failed HTTP ${response.status}`);
  return body;
}
async function edge(action,payload,token) {
  const response=await fetch(edgeUrl,{method:"POST",headers:{apikey:publicKey,authorization:`Bearer ${token}`,"content-type":"application/json"},body:JSON.stringify({action,...payload}),signal:AbortSignal.timeout(20000)});
  const body=await response.json().catch(()=>({}));
  return {status:response.status,body};
}
async function probe(action,payload,expectedStatus) {
  const result=await edge(action,payload,cashierSession.accessToken);
  assert.equal(result.status,expectedStatus,`${action} expected HTTP ${expectedStatus}; received ${result.status}`);
  evidence.access_checks.push({action,expected_status:expectedStatus,actual_status:result.status});
}
async function save() {
  await mkdir(resolve("artifacts"),{recursive:true});
  await writeFile(resolve("artifacts/cashier-access-evidence.json"),JSON.stringify(evidence,null,2));
}
async function main() {
  checkEnv();
  ownerSession=await tokenForExistingUser({baseUrl:base,publicKey,serviceRoleKey,userId:ownerUserId});
  cashierSession=await tokenForExistingUser({baseUrl:base,publicKey,serviceRoleKey,userId:cashierUserId});
  evidence.check_stage="auth_identity";
  const [ownerAuth,cashierAuth]=await Promise.all([authUser(ownerSession),authUser(cashierSession)]);
  assert.equal(ownerAuth.id,ownerUserId);
  assert.equal(ownerAuth.app_metadata?.platform_owner,true,"Owner must have boolean platform_owner=true.");
  assert.equal(cashierAuth.id,cashierUserId);
  assert.notEqual(cashierAuth.app_metadata?.platform_owner,true,"Platform Owner cannot be used as Cashier.");
  evidence.target_user_id=mask(cashierUserId);
  evidence.check_stage="owner_authorization";
  const ownerProbe=await edge("admin-list-staff",{},ownerSession.accessToken);
  assert.equal(ownerProbe.status,200,"Owner allowlist positive authorization probe must pass.");
  evidence.check_stage="cashier_profile_membership_assignment_lookup";
  const [profiles,memberships,assignments]=await Promise.all([
    rows("admin_profiles",{select:"user_id,role,permissions,is_active",user_id:`eq.${cashierUserId}`}),
    rows("tenant_memberships",{select:"id,user_id,tenant_id,role,permissions,status",user_id:`eq.${cashierUserId}`,status:"eq.active"}),
    rows("branch_assignments",{select:"id,user_id,branch_id,job_position_id,employment_status,starts_on,ends_on,branches!inner(tenant_id,status),job_positions!inner(code,is_active,default_permissions)",user_id:`eq.${cashierUserId}`,employment_status:"eq.active"})
  ]);
  evidence.observed_counts={admin_profiles:profiles.length,active_tenant_memberships:memberships.length,active_branch_assignments:assignments.length};
  evidence.check_stage="cashier_admin_profile";
  assert.equal(profiles.length,1,`Expected exactly one Admin Profile for designated Cashier; found ${profiles.length}.`);
  assert.equal(profiles[0].role,"branch_worker","Cashier Admin Profile role must be branch_worker.");
  assert.equal(profiles[0].is_active,true,"Cashier Admin Profile must be active.");
  assert.deepEqual(profiles[0].permissions,["pos"],`Cashier Admin Profile permissions must be exactly ["pos"].`);
  evidence.check_stage="cashier_active_tenant_membership";
  assert.equal(memberships.length,1,`Expected exactly one active Tenant Membership for designated Cashier; found ${memberships.length}.`);
  assert.equal(memberships[0].role,"cashier","Tenant Membership role must be cashier.");
  assert.equal(memberships[0].status,"active","Tenant Membership status must be active.");
  assert.deepEqual(memberships[0].permissions,["pos"],`Tenant Membership permissions must be exactly ["pos"].`);
  const tenantId=memberships[0].tenant_id;
  evidence.check_stage="cashier_effective_branch_assignment";
  const activeAssignments=assignments.filter(a=>a.starts_on<=today&&(!a.ends_on||a.ends_on>=today)&&a.branches?.tenant_id===tenantId&&a.branches?.status==="active"&&a.job_positions?.code==="cashier"&&a.job_positions?.is_active===true&&JSON.stringify(a.job_positions?.default_permissions)===JSON.stringify(["pos"]));
  evidence.observed_counts.effective_active_cashier_assignments=activeAssignments.length;
  assert.equal(activeAssignments.length,1,`Cashier must have exactly one effective active Cashier/POS assignment; found ${activeAssignments.length}.`);
  const branchId=activeAssignments[0].branch_id;
  evidence.tenant_id=mask(tenantId); evidence.assigned_branch_id=mask(branchId);
  evidence.check_stage="branch_isolation_fixture_lookup";
  const [sameTenant,foreign]=await Promise.all([
    rows("branches",{select:"id,tenant_id,status",tenant_id:`eq.${tenantId}`,status:"eq.active"}),
    rows("branches",{select:"id,tenant_id,status",tenant_id:`neq.${tenantId}`,status:"eq.active"})
  ]);
  const unassigned=sameTenant.find(b=>b.id!==branchId);
  const foreignBranch=foreign.find(b=>b.tenant_id!==tenantId);
  assert.ok(unassigned,"An active unassigned branch in the same tenant is required.");
  assert.ok(foreignBranch,"An active branch in another tenant is required.");
  evidence.same_tenant_unassigned_branch_id=mask(unassigned.id); evidence.foreign_tenant_branch_id=mask(foreignBranch.id);
  evidence.check_stage="branch_isolation_probes";
  await probe("erp-list-shifts",{branch_id:branchId},200);
  await probe("erp-list-shifts",{branch_id:unassigned.id},403);
  await probe("erp-list-shifts",{branch_id:foreignBranch.id},403);
  await probe("erp-list-assignments",{branch_id:branchId},403);
  await probe("erp-list-inventory",{branch_id:branchId},403);
  evidence.check_stage="owner_audit_trail";
  const audits=await rows("admin_audit_logs",{select:"id,actor_user_id,action,entity_type,entity_id,metadata,created_at",action:"in.(tenant_membership_cashier_access_updated,tenant_membership_cashier_access_verified)",metadata:`cs.${JSON.stringify({target_user_id:cashierUserId,tenant_id:tenantId,branch_id:branchId})}`,order:"created_at.desc",limit:"10"});
  const accessAudit=audits.filter(a=>["tenant_membership_cashier_access_updated","tenant_membership_cashier_access_verified"].includes(a.action)&&a.actor_user_id===ownerUserId&&a.metadata?.target_user_id===cashierUserId&&a.metadata?.tenant_id===tenantId&&a.metadata?.branch_id===branchId);
  assert.ok(accessAudit.length>0,"Owner-audited Cashier permission transition must exist for this exact user, tenant, and branch.");
  evidence.audit_events=accessAudit.map(a=>({id:mask(a.id),actor_user_id:mask(a.actor_user_id),action:a.action,entity_type:a.entity_type,entity_id:mask(a.entity_id),created_at:a.created_at}));
  evidence.result="PASS"; evidence.completed_at=new Date().toISOString(); await save();
  console.log("PASS: Cashier POS-only permissions and branch isolation are verified; no branch or business data was mutated.");
}
try { await main(); }
catch(error) { evidence.result="FAIL"; evidence.failed_check=evidence.check_stage; evidence.error=String(error?.message||error).slice(0,500); evidence.completed_at=new Date().toISOString(); await save().catch(()=>{}); console.error("FAIL:",evidence.error); process.exitCode=1; }
finally {
  for(const session of [cashierSession,ownerSession]) if(session?.accessToken) {
    try { await revokeLocalSession({baseUrl:base,publicKey,accessToken:session.accessToken}); }
    catch(error) { evidence.cleanup_errors=(evidence.cleanup_errors||[]).concat(String(error?.message||error).slice(0,200)); }
  }
  if(evidence.cleanup_errors?.length) await save().catch(()=>{});
}
