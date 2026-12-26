import test from"node:test";import assert from"node:assert/strict";import{readFileSync}from"node:fs";import{spawnSync}from"node:child_process";
const w=readFileSync(".github/workflows/dlice-master-staging-acceptance.yml","utf8"),tenantJob=w.slice(w.indexOf("  tenant-isolation:"),w.indexOf("  migration-reconciliation:")),p=readFileSync("tests/runtime/dlice-tenant-jwt-isolation.mjs","utf8"),h=readFileSync("tests/runtime/staging-passwordless-auth.mjs","utf8");
test("P01-P15 requires six unique role identities and uses role-based labels only",()=>{for(const id of["P01","P02","P03","P04","P05","P06","P07","P08","P09","P10","P11","P12","P13","P14","P15"])assert.ok(p.includes('"'+id+'"'));for(const n of["STAGING_OWNER_USER_ID","STAGING_RESELLER_USER_ID","STAGING_BRANCH_MANAGER_USER_ID","STAGING_CASHIER_USER_ID","STAGING_FINANCE_USER_ID","STAGING_IT_USER_ID"]){assert.ok(p.includes(n));assert.ok(w.includes(n));}assert.match(p,/new Set\(Object\.values\(ids\)\)\.size!==6/);assert.match(p,/for\(const \[role,userId\] of Object\.entries\(ids\)\)/);assert.match(p,/role\+"_auth_identity_not_verified"/);assert.doesNotMatch(p,/STAGING_TENANT_[A-Z]_|QA-(?:DLICE|TENANT)-[A-Z]/);assert.doesNotMatch(w,/STAGING_TENANT_[A-Z]_|QA-(?:DLICE|TENANT)-[A-Z]/);});
test("IT remains non-member and unassigned; no fixture grants Branch Manager rights",()=>{assert.match(p,/STAGING_IT_must_have_zero_memberships_and_branch_assignments/);assert.match(p,/tenant_memberships/);assert.match(p,/branch_assignments/);assert.match(p,/erp-list-tenant-memberships/);assert.match(p,/IT operational inventory denied/);assert.doesNotMatch(w,/repair.*fixture/i);});
test("Branch Manager proves non-empty own-branch access and denies lateral branch reads",()=>{assert.match(p,/branch_manager_active_membership_required/);assert.match(p,/branch_manager_active_assignment_required/);assert.match(p,/role!=="branch_worker"/);assert.match(p,/STAGING_IT_must_have_no_operational_profile/);assert.match(p,/\[401,403\]\.includes\(itMembership\.status\)/);assert.match(p,/balances\.length>0/);assert.match(p,/membershipTenantIds/);assert.match(p,/assignedInventory/);assert.match(p,/sameTenantUnassigned/);assert.match(p,/sameTenantCross\.status===403/);assert.match(p,/foreignCross\.status===403/);});
test("IT is checked at action, REST/RLS and RPC boundaries",()=>{assert.match(p,/\[401,403\]\.includes\(itInv\.status\)/);assert.match(p,/denied=/);assert.match(p,/\[401,403,404,405\]\.includes\(rpc\.status\)/);});
test("temporary sessions are revoked and secrets are not logged",()=>{assert.match(p,/revokeLocalSession/);assert.match(h,/auth\/v1\/logout\?scope=local/);assert.match(p,/secretValuesPrinted:false/);assert.doesNotMatch(p,/console\.log\([^\n]*(?:accessToken|serviceRoleKey|publicKey)/);});
test("missing credentials block all probes",()=>{const r=spawnSync(process.execPath,["tests/runtime/dlice-tenant-jwt-isolation.mjs"],{encoding:"utf8",env:{PATH:process.env.PATH??""}});assert.notEqual(r.status,0);const rows=(r.stdout+"\n"+r.stderr).split(/\r?\n/).flatMap(x=>{try{return[JSON.parse(x)]}catch{return[]}}),ps=rows.filter(x=>/^P\d\d$/.test(x.probeId));assert.equal(ps.length,15);assert.ok(ps.every(x=>x.status==="BLOCKED"&&x.executed===false));});

test("P08 includes private Storage access denial for Branch Manager and Auth-only IT with a populated admin baseline",()=>{assert.match(p,/storage\/v1\/object\/list\/dlice-payment-proofs/);assert.match(p,/for\(const role of \["branchManager","it"\]\)/);assert.match(p,/storageBaselineVerified/);assert.match(p,/adminVisibleRows/);assert.match(p,/storageDenied/);assert.match(p,/storageBucket:"dlice-payment-proofs"/);});

test("P10-P15 include independent Reseller, Cashier and Finance positive/negative probes",()=>{
  for(const id of ["P10","P11","P12","P13","P14","P15"]) assert.ok(p.includes('"'+id+'"'));
  for(const action of ["erp-list-reseller-order-catalog","erp-list-reseller-sales-orders","erp-list-held-pos-orders","erp-list-shifts","erp-list-cash-reconciliations"]) assert.ok(p.includes(action));
  assert.match(p,/Independent reseller probe group failed/);
  assert.match(p,/Independent cashier probe group failed/);
  assert.match(p,/Independent finance probe group failed/);
});
test("role scopes require active membership grants and effective branch assignments",()=>{
  assert.match(p,/active_tenant_membership_required/);
  assert.match(p,/membership_permission_/);
  assert.match(p,/cashier_membership_must_be_exactly_one_pos_only_membership/);
  assert.match(p,/finance_active_membership_permission_required/);
  assert.match(p,/finance_active_finance_job_position_with_finance_permission_required/);
  assert.match(p,/same_tenant_unassigned_branch_fixture_required/);
});
test("protected P01-P15 workflow is manual-only on trusted Staging",()=>{
  assert.ok(w.includes("workflow_dispatch:"));
  assert.ok(tenantJob.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(tenantJob.includes("environment: staging"));
  assert.ok(tenantJob.includes("github.ref == 'refs/heads/staging'"));
  assert.ok(tenantJob.includes("Run read-only role-based P01-P15"));
  assert.ok(tenantJob.includes("Execute protected P01-P15"));
  assert.ok(tenantJob.includes("Validate complete P01-P15 runner and contract without Staging credentials"));
  assert.ok(tenantJob.includes("summary?.blocked ?? 15"));
  assert.ok(w.includes("cancel-in-progress: false"));
  assert.doesNotMatch(tenantJob,/^  (push|pull_request):/m);
});


test("closed fail-closed cross-module outcome is BLOCKED, never an authorization failure or E6 prerequisite",()=>{
  assert.match(tenantJob,/acceptance_status:\s*\$\{\{\s*steps\.acceptance-classification\.outputs\.status\s*\}\}/);
  assert.match(tenantJob,/CROSS_MODULE_EXIT_CODE:\s*\$\{\{\s*steps\.cross-module\.outputs\.exit_code\s*\}\}/);
  assert.match(tenantJob,/CROSS_MODULE_EXIT_CODE:-\\}"\\s*=\\s*"2"[\\s\\S]*?status="blocked"/);
  assert.match(tenantJob,/ACCEPTANCE BLOCKED:[\s\S]*?not an authorization failure and is not PASS/);
  assert.match(tenantJob,/Cross-module outcome:/);
  assert.match(w,/needs\.tenant-isolation\.outputs\.acceptance_status == 'success'/);
  assert.match(w,/TENANT:\s*\$\{\{\s*needs\.tenant-isolation\.outputs\.acceptance_status \|\| needs\.tenant-isolation\.result\s*\}\}/);
});
