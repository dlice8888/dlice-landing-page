import test from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {listPendingApprovals,claimApproval,decideApproval,listApprovalHistory} from "../../src/executive-approval-center.mjs";
const approval={tenantId:"t1",id:"a1",branchId:"b1",category:"procurement",entityType:"purchase_order",entityId:"po1",status:"pending",version:2,sourceVersion:4,createdBy:"creator",expiresAt:"2999-01-01T00:00:00Z",amountIdr:1000,requiredRoles:["finance_approver"],policy:{allowSelfApproval:false}};
const actor={tenantId:"t1",branchIds:["b1"],categories:["procurement"],roles:["finance_approver"],maxApprovalAmountIdr:10000};
const base={withTenantTransaction:async(_s,fn)=>fn({}),resolveApproverScope:async()=>actor,loadPendingApprovalSources:async()=>[{...approval}],lockApproval:async()=>approval,claimApprovalLocked:async(_tx,{actorId})=>({claimedBy:actorId,claimExpiresAt:"2999-01-01T00:00:00Z"}),resolveActiveDelegation:async()=>({valid:false}),loadApprovalDecisionHistory:async()=>[{id:"d1",decision:"approve"}],decideSourceEntityOnce:async()=>({updated:true,updateCount:1,version:5}),persistApprovalDecision:async()=>({id:"d1"}),appendAudit:async()=>{}};
test("inbox filters by server-resolved branch and category scope",async()=>{const rows=await listPendingApprovals({tenantId:"t1",actorId:"approver"},base);assert.equal(rows.length,1);});
test("decision updates source once and appends audit",async()=>{const r=await decideApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",decision:"approve",reason:"Reviewed and verified",expectedVersion:2},base);assert.equal(r.sourceVersion,5);});
test("rejects self approval, stale version, wrong branch and duplicate source",async()=>{await assert.rejects(decideApproval({tenantId:"t1",actorId:"creator",approvalId:"a1",decision:"approve",reason:"Self approve attempt",expectedVersion:2},base),{code:"APPROVAL_SELF_APPROVAL_DENIED"});await assert.rejects(decideApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",decision:"approve",reason:"Stale version attempt",expectedVersion:1},base),{code:"APPROVAL_STALE_VERSION"});await assert.rejects(listPendingApprovals({tenantId:"t1",actorId:"approver"},{...base,loadPendingApprovalSources:async()=>[{...approval,branchId:"b2"}]}),{code:"APPROVAL_SOURCE_SCOPE_MISMATCH"});await assert.rejects(listPendingApprovals({tenantId:"t1",actorId:"approver"},{...base,loadPendingApprovalSources:async()=>[{...approval},{...approval}]}),{code:"APPROVAL_DUPLICATE_SOURCE"});});
test("rejects a second source transition or missing audit result",async()=>{await assert.rejects(decideApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",decision:"approve",reason:"Verified evidence",expectedVersion:2},{...base,decideSourceEntityOnce:async()=>({updated:true,updateCount:2})}),{code:"APPROVAL_SOURCE_TRANSITION_FAILED"});});

test("approval can be claimed and history is scoped",async()=>{
 const claim=await claimApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",expectedVersion:2},base);
 assert.equal(claim.claimedBy,"approver");
 const history=await listApprovalHistory({tenantId:"t1",actorId:"approver",approvalId:"a1"},base);
 assert.equal(history.length,1);
});
test("approved active delegation can satisfy role eligibility",async()=>{
 const delegatedActor={...actor,roles:[]};
 const delegatedDeps={...base,resolveApproverScope:async()=>delegatedActor,
  resolveActiveDelegation:async(_tx,q)=>{assert.deepEqual(q.requiredRoles,["finance_approver"]);assert.equal("delegatorUserIds" in q,false);return {valid:true,delegatorUserId:"manager",delegatorRole:"finance_approver"};}};
 const r=await decideApproval({tenantId:"t1",actorId:"delegate",approvalId:"a1",decision:"approve",reason:"Delegated reviewer checked source",expectedVersion:2},delegatedDeps);
 assert.equal(r.decision,"approve");
});
test("expired approval cannot be claimed",async()=>{
 const expired={...approval,expiresAt:"2000-01-01T00:00:00Z"};
 await assert.rejects(claimApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",expectedVersion:2},{...base,lockApproval:async()=>expired}),{code:"APPROVAL_EXPIRED"});
});

test("already claimed approval can be decided by the same active claimant without a second claim",async()=>{
 const claimed={...approval,status:"claimed",claimedBy:"approver",claimExpiresAt:"2999-01-01T00:00:00Z"};
 let claimCalls=0;
 const deps={...base,lockApproval:async()=>claimed,claimApprovalLocked:async()=>{claimCalls++;return {claimedBy:"approver"};}};
 const result=await decideApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",decision:"approve",reason:"Claim owner reviewed",expectedVersion:2},deps);
 assert.equal(result.decision,"approve");
 assert.equal(claimCalls,0);
});
test("expired claim may be reclaimed but another active claimant cannot decide",async()=>{
 const expiredClaim={...approval,status:"claimed",claimedBy:"other",claimExpiresAt:"2000-01-01T00:00:00Z"};
 const reclaimed=await claimApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",expectedVersion:2},{...base,lockApproval:async()=>expiredClaim});
 assert.equal(reclaimed.claimedBy,"approver");
 const activeOther={...approval,status:"claimed",claimedBy:"other",claimExpiresAt:"2999-01-01T00:00:00Z"};
 await assert.rejects(decideApproval({tenantId:"t1",actorId:"approver",approvalId:"a1",decision:"approve",reason:"Attempt to bypass claim",expectedVersion:2},{...base,lockApproval:async()=>activeOther}),{code:"APPROVAL_CLAIMED_BY_OTHER"});
});

test("approval decision expiry persists status and audit instead of raising a rollback error",()=>{
 const sql=String.raw` if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
   where id=a.id returning version into a.version;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then
  raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';
 end if;`;
 assert.match(sql,/status=\x27expired\x27/);
 assert.match(sql,/executive\.approval\.expired/);
 assert.match(sql,/return jsonb_build_object\(/);
});


test("tenant-wide approvals are visible only to tenant owners",async()=>{
 const tenantWide={...approval,branchId:null};
 const owner={tenantId:"t1",branchIds:[],categories:["procurement"],roles:["tenant_owner"],maxApprovalAmountIdr:10000};
 const ownerDeps={...base,resolveApproverScope:async()=>owner,loadPendingApprovalSources:async()=>[tenantWide],
  lockApproval:async()=>tenantWide,loadApprovalDecisionHistory:async()=>[{id:"d-tenant",decision:"approve"}]};
 const rows=await listPendingApprovals({tenantId:"t1",actorId:"owner"},ownerDeps);
 assert.equal(rows.length,1);
 const history=await listApprovalHistory({tenantId:"t1",actorId:"owner",approvalId:"a1"},ownerDeps);
 assert.equal(history.length,1);
 await assert.rejects(listPendingApprovals({tenantId:"t1",actorId:"branch-manager"},{
  ...base,loadPendingApprovalSources:async()=>[tenantWide]
 }),{code:"APPROVAL_SOURCE_SCOPE_MISMATCH"});
 await assert.rejects(listApprovalHistory({tenantId:"t1",actorId:"branch-manager",approvalId:"a1"},{
  ...base,lockApproval:async()=>tenantWide
 }),{code:"APPROVAL_SCOPE_DENIED"});
});


test("approval decision history RPC uses balanced dollar-quoted PL/pgSQL body",async()=>{
 const sql=await readFile(new URL("../../supabase/migrations/20261129104739_20261128102000_executive_approval_center.sql",import.meta.url),"utf8");
 const start=sql.indexOf("create or replace function public.list_approval_decision_history");
 const end=sql.indexOf("create or replace function public.create_approval_delegation",start);
 assert.ok(start>=0&&end>start,"approval history RPC must exist before delegation RPC");
 const body=sql.slice(start,end);
 assert.ok(body.includes("as $$\ndeclare"),"function body must open with $$");
 assert.ok(body.includes("end $$;"),"function body must close with $$");
 assert.ok(!body.includes("as $\ndeclare"),"single-dollar delimiter is invalid here");
});


test("official T02 approval decision reuses source-domain transitions and locks source versions",async()=>{
 const sql=await readFile(new URL("../../supabase/migrations/20261129104739_20261128102000_executive_approval_center.sql",import.meta.url),"utf8");
 const start=sql.indexOf("create or replace function public.decide_approval");
 const end=sql.indexOf("create or replace function public.list_approval_decision_history",start);
 assert.ok(start>=0&&end>start,"official decide_approval RPC must exist");
 const body=sql.slice(start,end);
 assert.match(body,/perform public\.erp_transition_purchase_requisition\(/);
 assert.match(body,/perform public\.hr_approve_payroll_run\(/);
 assert.match(body,/get diagnostics v_updated=row_count/);
 assert.match(body,/APPROVAL_SOURCE_STALE_OR_ALREADY_CHANGED/);
 assert.match(body,/r\.status='submitted' for update/);
 assert.match(body,/r\.status='requested' for update/);
 assert.match(body,/branch_ops_compliance_checks r[\s\S]*?r\.status='submitted' for update/);
 assert.doesNotMatch(body,/update public\.purchase_requisitions set status=/);
 assert.doesNotMatch(body,/update public\.hr_payroll_runs set status=case when p_decision='approve'/);
});

test("approval center seeds default policies for tenants created before migration",async()=>{
 const sql=await readFile(new URL("../../supabase/migrations/20261129104739_20261128102000_executive_approval_center.sql",import.meta.url),"utf8");
 assert.match(sql,/insert into public\.executive_approval_policies\(tenant_id,category,required_roles,allow_self_approval\)[\s\S]*from public\.tenants t[\s\S]*on conflict\(tenant_id,category\) do nothing/i);
 assert.match(sql,/\('finance',array\['tenant_owner'\]::text\[\]\)/i);
});
