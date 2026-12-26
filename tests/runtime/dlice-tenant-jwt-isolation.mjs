// Role-based staging isolation acceptance. IT is deliberately a non-member, unassigned identity.
// No fixture repair, membership grant, branch assignment, or business-row mutation is performed.
import { performance } from "node:perf_hooks";
import { tokenForExistingUser, revokeLocalSession } from "./staging-passwordless-auth.mjs";
import { isServiceRoleKey, serviceRoleHeaders } from "./supabase-api-key.mjs";
const base=process.env.STAGING_SUPABASE_URL?.replace(/\/$/,""), publicKey=process.env.STAGING_SUPABASE_ANON_KEY, serviceRoleKey=process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const ids={owner:process.env.STAGING_OWNER_USER_ID,reseller:process.env.STAGING_RESELLER_USER_ID,branchManager:process.env.STAGING_BRANCH_MANAGER_USER_ID,cashier:process.env.STAGING_CASHIER_USER_ID,finance:process.env.STAGING_FINANCE_USER_ID,it:process.env.STAGING_IT_USER_ID};
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, decodeJwt=v=>{try{return JSON.parse(Buffer.from(v.split(".")[1],"base64url").toString("utf8"))}catch{return null}}, mask=v=>typeof v==="string"&&v.length>4?"…"+v.slice(-4):"unconfigured";
const specs=[["P01","STAGING_OWNER"],["P02","STAGING_BRANCH_MANAGER"],["P03","STAGING_IT"],["P04","STAGING_BRANCH_MANAGER"],["P05","STAGING_BRANCH_MANAGER"],["P06","STAGING_IT"],["P07","STAGING_IT"],["P08","STAGING_IT"],["P09","STAGING_IT"],["P10","STAGING_RESELLER"],["P11","STAGING_RESELLER"],["P12","STAGING_CASHIER"],["P13","STAGING_CASHIER"],["P14","STAGING_FINANCE"],["P15","STAGING_FINANCE"]];
const results=[],tokens={}; let ownBranch=null,ownTenant=null,foreignBranch=null;
function emit(id,status,actual,evidence={},start=performance.now()){const row={probeId:id,timestamp:new Date().toISOString(),status,actualResult:actual,evidence,durationMs:Math.max(0,Math.round(performance.now()-start)),executed:status!=="BLOCKED",secretValuesPrinted:false};results.push(row);console.log(JSON.stringify(row));}
async function rows(table,params){const q=new URLSearchParams(params),r=await fetch(base+"/rest/v1/"+table+"?"+q,{headers:{...serviceRoleHeaders(serviceRoleKey),accept:"application/json"},redirect:"manual"}),v=await r.json().catch(()=>null);if(!r.ok||!Array.isArray(v))throw Error("db_read_failed_"+table+"_"+r.status);return v;}
async function invoke(token,body){const r=await fetch(base+"/functions/v1/dlice-orders",{method:"POST",headers:{apikey:publicKey,authorization:"Bearer "+token,"content-type":"application/json"},body:JSON.stringify(body),redirect:"manual"}),t=await r.text();let p=null;try{p=t?JSON.parse(t):null}catch{}const headers={};for(const name of ["content-type","x-deno-execution-id","sb-request-id","x-supabase-api-version"]) {const value=r.headers.get(name);if(value)headers[name]=value.slice(0,160);}const error=p&&typeof p==="object"?{code:typeof p.code==="string"?p.code.slice(0,80):null,message:typeof p.message==="string"?p.message.slice(0,160):typeof p.error==="string"?p.error.slice(0,160):null}:null;return {status:r.status,payload:p,bytes:t.length,diagnostics:{action:typeof body.action==="string"?body.action:"unknown",headers,error}};}
function blocked(reason){for(const [id,role] of specs)emit(id,"BLOCKED",reason,{identity:role,executed:false});console.log(JSON.stringify({probeId:"SUMMARY",status:"FAIL",pass:0,fail:0,blocked:15,skipped:0,required:15,secretValuesPrinted:false}));process.exitCode=2;}
async function main(){
 const config=[["STAGING_SUPABASE_URL",base],["STAGING_SUPABASE_PUBLIC_KEY",publicKey],["STAGING_SUPABASE_SERVICE_ROLE_KEY",serviceRoleKey],...Object.entries(ids).map(([k,v])=>["STAGING_"+(k==="branchManager"?"BRANCH_MANAGER":k.toUpperCase())+"_USER_ID",v])];
 const missing=config.filter(([,v])=>!v||!String(v).trim()).map(([k])=>k),invalid=Object.entries(ids).filter(([,v])=>v&&!uuid.test(v)).map(([k])=>k);
 let target=false;try{const u=new URL(base);target=u.protocol==="https:"&&u.hostname==="higoadrzxnhzbbwhdbmh.supabase.co"}catch{}
 if(missing.length||invalid.length||!target||!isServiceRoleKey(serviceRoleKey)||!publicKey||publicKey.startsWith("sb_secret_")||new Set(Object.values(ids)).size!==6){console.log(JSON.stringify({probeId:"CONFIG",status:"FAIL",missing,invalid,target,identitiesDistinct:new Set(Object.values(ids)).size===6,valuesPrinted:false}));blocked("configuration_preflight_failed");return;}
 try{
  for(const [role,userId] of Object.entries(ids)){
   try{tokens[role]=(await tokenForExistingUser({baseUrl:base,publicKey,serviceRoleKey,userId})).accessToken;}
   catch{emit("PREFLIGHT","FAIL",role+"_auth_identity_not_verified",{identity:role,userIdMasked:mask(userId)});throw Error(role+"_auth_identity_not_verified");}
   emit("PREFLIGHT","PASS",role+"_auth_identity_exists",{identity:role,userIdMasked:mask(userId),emailConfirmed:true});
  }
  for(const role of ["owner","branchManager","it"]){
   const userId=ids[role];
   const profile=await rows("admin_profiles",{select:"user_id,role,is_active",user_id:"eq."+userId,limit:"2"});
   if(profile.length>1)throw Error(role+"_profile_ambiguous");
   if(role==="owner"&&(profile[0]?.role!=="owner"||profile[0]?.is_active!==true||decodeJwt(tokens[role])?.app_metadata?.platform_owner!==true))throw Error("owner_profile_or_platform_claim_invalid");
   if(role==="branchManager"&&(profile[0]?.role!=="branch_worker"||profile[0]?.is_active!==true))throw Error("branch_manager_profile_invalid");
   if(role==="it"&&profile.length!==0)throw Error("STAGING_IT_must_have_no_operational_profile");
   if(role==="owner"){const ownerStaff=await invoke(tokens.owner,{action:"admin-list-staff"});if(ownerStaff.status!==200||!Array.isArray(ownerStaff.payload?.staff))throw Error("owner_allowlisted_staff_admin_action_denied");emit("P01","PASS","Owner allowlisted staff-administration action verified",{userIdMasked:mask(userId),profileRole:profile[0]?.role??null,profileActive:profile[0]?.is_active??null,ownerAction:"admin-list-staff",ownerActionHttpStatus:ownerStaff.status,staffCount:ownerStaff.payload.staff.length});}else if(role==="branchManager") emit("P02","PASS","Branch Manager identity authenticated with active branch-worker profile",{userIdMasked:mask(userId),profileRole:profile[0]?.role??null,profileActive:profile[0]?.is_active??null}); else emit("P03","PASS","IT identity authenticated; absence of an operational profile is the expected least-privilege fixture",{userIdMasked:mask(userId),authIdentityVerified:true,operationalProfilePresent:false,expectedOperationalProfilePresent:false,leastPrivilegeFixture:"non_member_unassigned_IT",profileRole:null,profileActive:null});
  }
  const memberships=await rows("tenant_memberships",{select:"id,tenant_id,user_id,role,permissions,status",user_id:"eq."+ids.branchManager,status:"eq.active"});
  if(!memberships.length||memberships.some(m=>m.role!=="branch_manager"))throw Error("branch_manager_active_membership_required");
  const assignments=await rows("branch_assignments",{select:"id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",user_id:"eq."+ids.branchManager,employment_status:"eq.active"}),positions=await rows("job_positions",{select:"id,code,is_active",code:"eq.branch_manager",is_active:"eq.true"});
  const today=new Date().toISOString().slice(0,10),valid=assignments.filter(a=>a.starts_on<=today&&(!a.ends_on||a.ends_on>=today));
  if(!valid.length)throw Error("branch_manager_active_assignment_required");if(!positions.length||valid.some(a=>!positions.some(p=>p.id===a.job_position_id)))throw Error("branch_manager_job_position_not_verified");if(!memberships.some(m=>m.role==="branch_manager"&&Array.isArray(m.permissions)&&m.permissions.includes("inventory")))throw Error("branch_manager_inventory_permission_missing");
  const branchIds=[...new Set(valid.map(a=>a.branch_id))],branches=await rows("branches",{select:"id,tenant_id,status",id:"in.("+branchIds.join(",")+")",status:"eq.active"}),membershipTenantIds=new Set(memberships.filter(m=>m.role==="branch_manager"&&Array.isArray(m.permissions)&&m.permissions.includes("inventory")).map(m=>m.tenant_id)),assignedInventory=await rows("branch_inventory",{select:"branch_id",branch_id:"in.("+branchIds.join(",")+")"});
  const own=branches.find(b=>branchIds.includes(b.id)&&membershipTenantIds.has(b.tenant_id)&&assignedInventory.some(row=>row.branch_id===b.id));if(!own)throw Error("assigned_active_branch_with_inventory_and_matching_membership_required");ownBranch=own.id;ownTenant=own.tenant_id;
  const all=await rows("branches",{select:"id,tenant_id,status",status:"eq.active",limit:"1000"}),sameTenantUnassigned=all.find(b=>b.tenant_id===ownTenant&&!branchIds.includes(b.id)),foreign=all.find(b=>b.tenant_id!==ownTenant);if(!sameTenantUnassigned)throw Error("active_unassigned_same_tenant_branch_missing");if(!foreign)throw Error("active_foreign_tenant_branch_missing");foreignBranch=foreign.id;
  const itMemberships=await rows("tenant_memberships",{select:"id,status",user_id:"eq."+ids.it}),itAssignments=await rows("branch_assignments",{select:"id,employment_status",user_id:"eq."+ids.it});
  if(itMemberships.length||itAssignments.length)throw Error("STAGING_IT_must_have_zero_memberships_and_branch_assignments");
  const ownRead=await invoke(tokens.branchManager,{action:"erp-list-inventory",branch_id:ownBranch}),balances=ownRead.payload?.balances,ownScoped=Array.isArray(balances)&&balances.length>0&&balances.every(x=>x.branch_id===ownBranch);
  emit("P04",ownRead.status===200&&ownScoped?"PASS":"FAIL","Branch Manager assigned-branch inventory read",{httpStatus:ownRead.status,rowCount:Array.isArray(balances)?balances.length:null,nonEmptyRows:Array.isArray(balances)&&balances.length>0,rowsScoped:ownScoped,branchIdMasked:mask(ownBranch)});
  const sameTenantCross=await invoke(tokens.branchManager,{action:"erp-list-inventory",branch_id:sameTenantUnassigned.id}),foreignCross=await invoke(tokens.branchManager,{action:"erp-list-inventory",branch_id:foreignBranch}),crossDenied=sameTenantCross.status===403&&foreignCross.status===403;
  emit("P05",crossDenied?"PASS":"FAIL","Branch Manager unassigned same-tenant and foreign-tenant inventory denied",{sameTenantHttpStatus:sameTenantCross.status,foreignTenantHttpStatus:foreignCross.status,sameTenantBranchMasked:mask(sameTenantUnassigned.id),foreignBranchMasked:mask(foreignBranch)});
  const itMembership=await invoke(tokens.it,{action:"erp-list-tenant-memberships"});
  const p06=[401,403].includes(itMembership.status)&&itMemberships.length===0&&itAssignments.length===0;
  emit("P06",p06?"PASS":"FAIL","IT has no operational membership, profile, or branch assignment",{httpStatus:itMembership.status,databaseMembershipCount:itMemberships.length,branchAssignmentCount:itAssignments.length,profileCount:0});
  const itInv=await invoke(tokens.it,{action:"erp-list-inventory",branch_id:ownBranch});const itInventoryDenied=[401,403].includes(itInv.status);emit("P07",itInventoryDenied?"PASS":"FAIL","IT operational inventory denied",{httpStatus:itInv.status});
  const direct=await fetch(base+"/rest/v1/branches?id=eq."+encodeURIComponent(ownBranch)+"&select=id,tenant_id",{headers:{apikey:publicKey,authorization:"Bearer "+tokens.it,accept:"application/json"},redirect:"manual"}),directBody=await direct.json().catch(()=>null),denied=[401,403].includes(direct.status)||(direct.status===200&&Array.isArray(directBody)&&directBody.length===0);
  const storagePath=base+"/storage/v1/object/list/dlice-payment-proofs",storageBodyInput=JSON.stringify({prefix:"",limit:1,offset:0,sortBy:{column:"name",order:"asc"}});
  const adminStorage=await fetch(storagePath,{method:"POST",headers:{...serviceRoleHeaders(serviceRoleKey),"content-type":"application/json"},body:storageBodyInput,redirect:"manual"});
  const adminStorageBody=await adminStorage.json().catch(()=>null),adminStorageRows=Array.isArray(adminStorageBody)?adminStorageBody:Array.isArray(adminStorageBody?.data)?adminStorageBody.data:null;
  const storageBaselineVerified=adminStorage.status===200&&Array.isArray(adminStorageRows)&&adminStorageRows.length>0;
  const storageChecks=[];
  for(const role of ["branchManager","it"]){
   const storage=await fetch(storagePath,{method:"POST",headers:{apikey:publicKey,authorization:"Bearer "+tokens[role],"content-type":"application/json"},body:storageBodyInput,redirect:"manual"});
   const storageBody=await storage.json().catch(()=>null);
   const storageRows=Array.isArray(storageBody)?storageBody:Array.isArray(storageBody?.data)?storageBody.data:null;
   const storageDenied=[400,401,403].includes(storage.status)||(storage.status===200&&storageBaselineVerified&&Array.isArray(storageRows)&&storageRows.length===0);
   storageChecks.push({role,httpStatus:storage.status,visibleRows:Array.isArray(storageRows)?storageRows.length:null,denied:storageDenied});
  }
  const storageDenied=storageBaselineVerified&&storageChecks.length===2&&storageChecks.every(x=>x.denied);
  emit("P08",denied&&storageDenied?"PASS":"FAIL","IT direct REST/RLS and direct Storage access denied",{restHttpStatus:direct.status,restRowCount:Array.isArray(directBody)?directBody.length:null,storageBucket:"dlice-payment-proofs",adminListHttpStatus:adminStorage.status,adminVisibleRows:Array.isArray(adminStorageRows)?adminStorageRows.length:null,storageBaselineVerified,storageChecks});
  const rpc=await fetch(base+"/rest/v1/rpc/erp_create_stock_transfer",{method:"POST",headers:{apikey:publicKey,authorization:"Bearer "+tokens.it,"content-type":"application/json"},body:JSON.stringify({p_transfer_number:"SECURITY-IT-DENY-"+crypto.randomUUID(),p_source_branch_id:ownBranch,p_destination_branch_id:foreignBranch,p_items:[],p_actor_user_id:ids.it,p_idempotency_key:"security-it-"+crypto.randomUUID(),p_notes:"IT must not invoke server-only RPC"}),redirect:"manual"});

  emit("P09",[401,403,404,405].includes(rpc.status)?"PASS":"FAIL","IT direct stock-transfer RPC inaccessible",{httpStatus:rpc.status});

  // Role fixtures are discovered from authoritative Staging records. All requests below
  // are read-only; the test never creates orders, sales, cash movements, or settlements.
  async function roleScope(role,permission,accountType=null,requireAssignment=true){
   const userId=ids[role];
   const profile=await rows("admin_profiles",{select:"user_id,role,is_active,permissions",user_id:"eq."+userId,limit:"2"});
   if(profile.length!==1||profile[0].is_active!==true)throw new Error("FIXTURE_REQUIRED:"+role+"_exactly_one_active_operational_profile_required");
   const perms=Array.isArray(profile[0].permissions)?profile[0].permissions:[];
   const memberships=await rows("tenant_memberships",{select:"tenant_id,role,permissions,status",user_id:"eq."+userId,status:"eq.active"});
   if(!memberships.length)throw new Error("FIXTURE_REQUIRED:"+role+"_active_tenant_membership_required");
   // The Edge authorization source is active tenant_memberships, not the legacy
   // admin_profiles.permissions field. Check the same effective grant as getAdmin().
   if(!memberships.some(m=>Array.isArray(m.permissions)&&(m.permissions.includes("*")||m.permissions.includes(permission))))throw new Error("FIXTURE_REQUIRED:"+role+"_membership_permission_"+permission+"_required");
   if(role==="cashier"&&(profile[0].role!=="branch_worker"||JSON.stringify(perms)!==JSON.stringify(["pos"])))throw new Error("FIXTURE_REQUIRED:"+"cashier_profile_must_be_branch_worker_with_pos_only_permission");
   if(role==="cashier"&&(memberships.length!==1||memberships[0].role!=="cashier"||JSON.stringify(memberships[0].permissions)!==JSON.stringify(["pos"])))throw new Error("FIXTURE_REQUIRED:"+"cashier_membership_must_be_exactly_one_pos_only_membership");
   if(role==="finance"&&!memberships.some(m=>Array.isArray(m.permissions)&&m.permissions.includes("finance")))throw new Error("FIXTURE_REQUIRED:"+"finance_active_membership_permission_required");
   if(["cashier","finance"].includes(role)&&memberships.some(m=>["tenant_owner","tenant_admin"].includes(m.role)))throw new Error("FIXTURE_REQUIRED:"+role+"_must_not_use_tenant_admin_membership_for_branch_scope");
   const tenantIds=[...new Set(memberships.map(m=>m.tenant_id))];
   const tenants=await rows("tenants",{select:"id,account_type,status",id:"in.("+tenantIds.join(",")+")"});
   const activeTenants=tenants.filter(t=>(!accountType||t.account_type===accountType)&&["active","trial"].includes(t.status));
   if(!activeTenants.length)throw new Error("FIXTURE_REQUIRED:"+role+"_matching_active_tenant_required");
   const assignments=await rows("branch_assignments",{select:"branch_id,job_position_id,employment_status,starts_on,ends_on",user_id:"eq."+userId,employment_status:"eq.active"});
   const today=new Date().toISOString().slice(0,10);
   const valid=assignments.filter(a=>a.starts_on<=today&&(!a.ends_on||a.ends_on>=today));
   const assignedIds=[...new Set(valid.map(a=>a.branch_id))];
   const branches=await rows("branches",{select:"id,tenant_id,status",tenant_id:"in.("+activeTenants.map(t=>t.id).join(",")+")",status:"eq.active",limit:"1000"});
   const candidate=branches.find(b=>memberships.some(m=>m.tenant_id===b.tenant_id&&["tenant_owner","tenant_admin"].includes(m.role))||assignedIds.includes(b.id));
   if(!candidate)throw new Error("FIXTURE_REQUIRED:"+role+"_active_authorized_branch_required");
   if(requireAssignment&&!assignedIds.includes(candidate.id))throw new Error("FIXTURE_REQUIRED:"+role+"_active_branch_assignment_required");
   if(role==="cashier"){
    const positionIds=[...new Set(valid.filter(a=>a.branch_id===candidate.id).map(a=>a.job_position_id))];
    const positions=await rows("job_positions",{select:"id,code,is_active,default_permissions",id:"in.("+positionIds.join(",")+")"});
    if(!positions.some(p=>p.code==="cashier"&&p.is_active===true&&JSON.stringify(p.default_permissions)===JSON.stringify(["pos"])))throw new Error("FIXTURE_REQUIRED:"+"cashier_active_cashier_job_position_with_pos_only_permission_required");
   }
   if(role==="finance"){
    const positionIds=[...new Set(valid.filter(a=>a.branch_id===candidate.id).map(a=>a.job_position_id))];
    const positions=await rows("job_positions",{select:"id,code,is_active,default_permissions",id:"in.("+positionIds.join(",")+")"});
    if(!positions.some(p=>["finance_clerk","finance_controller"].includes(p.code)&&p.is_active===true&&Array.isArray(p.default_permissions)&&p.default_permissions.includes("finance")))throw new Error("FIXTURE_REQUIRED:"+"finance_active_finance_job_position_with_finance_permission_required");
   }
   const unassigned=requireAssignment?branches.find(b=>b.tenant_id===candidate.tenant_id&&b.id!==candidate.id&&!assignedIds.includes(b.id)):null;
   if(requireAssignment&&!unassigned)throw new Error("FIXTURE_REQUIRED:"+role+"_same_tenant_unassigned_branch_fixture_required");
   return {profile:profile[0],branch:candidate,unassigned,tenant:activeTenants.find(t=>t.id===candidate.tenant_id),assignedIds};
  }

  try{
   const resellerScope=await roleScope("reseller","orders","reseller",false);
   const resellerCatalog=await invoke(tokens.reseller,{action:"erp-list-reseller-order-catalog",branch_id:resellerScope.branch.id});
   const resellerOrders=await invoke(tokens.reseller,{action:"erp-list-reseller-sales-orders",branch_id:resellerScope.branch.id,limit:5});
   const resellerForeignBranches=await rows("branches",{select:"id,tenant_id,status",status:"eq.active",limit:"1000"}); const resellerForeignBranch=resellerForeignBranches.find(b=>b.tenant_id!==resellerScope.branch.tenant_id); if(!resellerForeignBranch)throw Error("reseller_foreign_tenant_branch_fixture_required"); const resellerForeign=await invoke(tokens.reseller,{action:"erp-list-reseller-sales-orders",branch_id:resellerForeignBranch.id,limit:5});
   const resellerPosShift=await invoke(tokens.reseller,{action:"erp-list-shifts",branch_id:resellerScope.branch.id});
   emit("P10",resellerCatalog.status===200&&resellerOrders.status===200?"PASS":"FAIL","Reseller reads own tenant catalog and sales-order list",{catalogHttpStatus:resellerCatalog.status,salesOrdersHttpStatus:resellerOrders.status,branchIdMasked:mask(resellerScope.branch.id),tenantAccountType:resellerScope.tenant.account_type});
   emit("P11",resellerForeign.status===403&&resellerPosShift.status===403?"PASS":"FAIL","Reseller is denied foreign-tenant sales orders and the certified read-only POS shift action",{foreignTenantHttpStatus:resellerForeign.status,posReadHttpStatus:resellerPosShift.status,posReadDiagnostics:resellerPosShift.diagnostics,expectedPosReadHttpStatus:403,foreignBranchMasked:mask(resellerForeignBranch.id)});
  }catch(e){
   const message=e instanceof Error?e.message:"unknown_error";
   const fixtureBlocked=message.startsWith("FIXTURE_REQUIRED:");
   for(const id of ["P10","P11"])if(!results.some(x=>x.probeId===id))emit(id,fixtureBlocked?"BLOCKED":"FAIL",fixtureBlocked?"Required role fixture missing: "+message.slice("FIXTURE_REQUIRED:".length):"Independent reseller probe group failed",{noSecretsLogged:true,prerequisiteBlocked:fixtureBlocked});
  }

  try{
   const cashierScope=await roleScope("cashier","pos",null,true);
   const cashierOwn=await invoke(tokens.cashier,{action:"erp-list-held-pos-orders",branch_id:cashierScope.branch.id});
   const cashierUnassigned=await invoke(tokens.cashier,{action:"erp-list-held-pos-orders",branch_id:cashierScope.unassigned.id});
   const cashierFinance=await invoke(tokens.cashier,{action:"erp-list-cash-reconciliations",branch_id:cashierScope.branch.id});
   emit("P12",cashierOwn.status===200?"PASS":"FAIL","Cashier reads held POS orders in assigned branch",{httpStatus:cashierOwn.status,branchIdMasked:mask(cashierScope.branch.id)});
   emit("P13",cashierUnassigned.status===403&&cashierFinance.status===403?"PASS":"FAIL","Cashier is denied unassigned-branch POS and Finance reconciliation",{unassignedBranchHttpStatus:cashierUnassigned.status,financeActionHttpStatus:cashierFinance.status,unassignedBranchMasked:mask(cashierScope.unassigned.id)});
  }catch(e){
   const message=e instanceof Error?e.message:"unknown_error";
   const fixtureBlocked=message.startsWith("FIXTURE_REQUIRED:");
   for(const id of ["P12","P13"])if(!results.some(x=>x.probeId===id))emit(id,fixtureBlocked?"BLOCKED":"FAIL",fixtureBlocked?"Required role fixture missing: "+message.slice("FIXTURE_REQUIRED:".length):"Independent cashier probe group failed",{noSecretsLogged:true,prerequisiteBlocked:fixtureBlocked});
  }

  try{
   const financeScope=await roleScope("finance","finance",null,true);
   const financeOwn=await invoke(tokens.finance,{action:"erp-list-cash-reconciliations",branch_id:financeScope.branch.id});
   const financeUnassigned=await invoke(tokens.finance,{action:"erp-list-cash-reconciliations",branch_id:financeScope.unassigned.id});
   const financePos=await invoke(tokens.finance,{action:"erp-list-held-pos-orders",branch_id:financeScope.branch.id});
   emit("P14",financeOwn.status===200?"PASS":"FAIL","Finance reads cash reconciliations in assigned branch",{httpStatus:financeOwn.status,branchIdMasked:mask(financeScope.branch.id)});
   emit("P15",financeUnassigned.status===403&&financePos.status===403?"PASS":"FAIL","Finance is denied unassigned-branch reconciliation and POS-only action",{unassignedBranchHttpStatus:financeUnassigned.status,posActionHttpStatus:financePos.status,unassignedBranchMasked:mask(financeScope.unassigned.id)});
  }catch(e){
   const message=e instanceof Error?e.message:"unknown_error";
   const fixtureBlocked=message.startsWith("FIXTURE_REQUIRED:");
   for(const id of ["P14","P15"])if(!results.some(x=>x.probeId===id))emit(id,fixtureBlocked?"BLOCKED":"FAIL",fixtureBlocked?"Required role fixture missing: "+message.slice("FIXTURE_REQUIRED:".length):"Independent finance probe group failed",{noSecretsLogged:true,prerequisiteBlocked:fixtureBlocked});
  }
 }catch(e){const pending=specs.find(([id])=>!results.some(x=>x.probeId===id)),message=e instanceof Error?e.message:"unknown_error",fixtureBlocked=message.startsWith("FIXTURE_REQUIRED:");if(pending)emit(pending[0],fixtureBlocked?"BLOCKED":"FAIL",fixtureBlocked?"Required role fixture missing: "+message.slice("FIXTURE_REQUIRED:".length):"Probe stopped: "+message,{noSecretsLogged:true,prerequisiteBlocked:fixtureBlocked});for(const [id,role] of specs)if(!results.some(x=>x.probeId===id))emit(id,"BLOCKED","not_run_after_prior_failure",{identity:role});}
 finally{for(const token of Object.values(tokens))try{await revokeLocalSession({baseUrl:base,publicKey,accessToken:token})}catch{}}
 const requiredProbes=results.filter(x=>/^P\d\d$/.test(x.probeId));
 const pass=requiredProbes.filter(x=>x.status==="PASS").length,fail=requiredProbes.filter(x=>x.status==="FAIL").length,blockedCount=requiredProbes.filter(x=>x.status==="BLOCKED").length,ok=pass===15&&fail===0&&blockedCount===0;
 console.log(JSON.stringify({probeId:"SUMMARY",timestamp:new Date().toISOString(),status:ok?"PASS":"FAIL",pass,fail,blocked:blockedCount,skipped:0,required:15,secretValuesPrinted:false}));if(!ok)process.exitCode=1;
}
await main();
