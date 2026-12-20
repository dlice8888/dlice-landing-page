// Role-based staging isolation acceptance. IT is deliberately a non-member, unassigned identity.
// No fixture repair, membership grant, branch assignment, or business-row mutation is performed.
import { performance } from "node:perf_hooks";
import { tokenForExistingUser, revokeLocalSession } from "./staging-passwordless-auth.mjs";
import { isServiceRoleKey, serviceRoleHeaders } from "./supabase-api-key.mjs";
const base=process.env.STAGING_SUPABASE_URL?.replace(/\/$/,""), publicKey=process.env.STAGING_SUPABASE_ANON_KEY, serviceRoleKey=process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const ids={owner:process.env.STAGING_OWNER_USER_ID,reseller:process.env.STAGING_RESELLER_USER_ID,branchManager:process.env.STAGING_BRANCH_MANAGER_USER_ID,cashier:process.env.STAGING_CASHIER_USER_ID,finance:process.env.STAGING_FINANCE_USER_ID,it:process.env.STAGING_IT_USER_ID};
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, decodeJwt=v=>{try{return JSON.parse(Buffer.from(v.split(".")[1],"base64url").toString("utf8"))}catch{return null}}, mask=v=>typeof v==="string"&&v.length>4?"…"+v.slice(-4):"unconfigured";
const specs=[["P01","STAGING_OWNER"],["P02","STAGING_BRANCH_MANAGER"],["P03","STAGING_IT"],["P04","STAGING_BRANCH_MANAGER"],["P05","STAGING_BRANCH_MANAGER"],["P06","STAGING_IT"],["P07","STAGING_IT"],["P08","STAGING_IT"],["P09","STAGING_IT"]];
const results=[],tokens={}; let ownBranch=null,ownTenant=null,foreignBranch=null;
function emit(id,status,actual,evidence={},start=performance.now()){const row={probeId:id,timestamp:new Date().toISOString(),status,actualResult:actual,evidence,durationMs:Math.max(0,Math.round(performance.now()-start)),executed:status!=="BLOCKED",secretValuesPrinted:false};results.push(row);console.log(JSON.stringify(row));}
async function rows(table,params){const q=new URLSearchParams(params),r=await fetch(base+"/rest/v1/"+table+"?"+q,{headers:{...serviceRoleHeaders(serviceRoleKey),accept:"application/json"},redirect:"manual"}),v=await r.json().catch(()=>null);if(!r.ok||!Array.isArray(v))throw Error("db_read_failed_"+table+"_"+r.status);return v;}
async function invoke(token,body){const r=await fetch(base+"/functions/v1/dlice-orders",{method:"POST",headers:{apikey:publicKey,authorization:"Bearer "+token,"content-type":"application/json"},body:JSON.stringify(body),redirect:"manual"}),t=await r.text();let p=null;try{p=t?JSON.parse(t):null}catch{}return {status:r.status,payload:p,bytes:t.length};}
function blocked(reason){for(const [id,role] of specs)emit(id,"BLOCKED",reason,{identity:role,executed:false});console.log(JSON.stringify({probeId:"SUMMARY",status:"FAIL",pass:0,fail:0,blocked:9,skipped:0,required:9,secretValuesPrinted:false}));process.exitCode=2;}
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
  const cashierMemberships=await rows("tenant_memberships",{select:"id,tenant_id,user_id,role,status",user_id:"eq."+ids.cashier,status:"eq.active",role:"eq.cashier"});
  const cashierAssignments=await rows("branch_assignments",{select:"id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",user_id:"eq."+ids.cashier,employment_status:"eq.active"});
  const cashierPositions=await rows("job_positions",{select:"id,code,is_active",code:"eq.cashier",is_active:"eq.true"});
  const today=new Date().toISOString().slice(0,10);
  const validCashierAssignments=cashierAssignments.filter(a=>a.starts_on<=today&&(!a.ends_on||a.ends_on>=today)&&cashierPositions.some(p=>p.id===a.job_position_id));
  const cashierBranches=validCashierAssignments.length?await rows("branches",{select:"id,tenant_id,status",id:"in.("+[...new Set(validCashierAssignments.map(a=>a.branch_id))].join(",")+")",status:"eq.active"}):[];
  const cashierTenantIds=new Set(cashierMemberships.map(m=>m.tenant_id));
  const cashierRoleVerified=cashierMemberships.length===1&&validCashierAssignments.length>0&&cashierBranches.some(b=>cashierTenantIds.has(b.tenant_id));
  if(!cashierRoleVerified){
   emit("PREFLIGHT","FAIL","cashier_identity_missing_active_cashier_membership_or_branch_assignment",{identity:"cashier",userIdMasked:mask(ids.cashier),activeCashierMembershipCount:cashierMemberships.length,validCashierAssignmentCount:validCashierAssignments.length,valuesPrinted:false});
   throw Error("cashier_identity_role_assignment_not_verified");
  }
  emit("PREFLIGHT","PASS","cashier_active_membership_and_branch_assignment_verified",{identity:"cashier",userIdMasked:mask(ids.cashier),activeCashierMembershipCount:cashierMemberships.length,validCashierAssignmentCount:validCashierAssignments.length,valuesPrinted:false});
  for(const role of ["owner","branchManager","it"]){
   const userId=ids[role];
   const profile=await rows("admin_profiles",{select:"user_id,role,is_active",user_id:"eq."+userId,limit:"2"});
   if(profile.length>1)throw Error(role+"_profile_ambiguous");
   if(role==="owner"&&(profile[0]?.role!=="owner"||profile[0]?.is_active!==true||decodeJwt(tokens[role])?.app_metadata?.platform_owner!==true))throw Error("owner_profile_or_platform_claim_invalid");
   if(role==="branchManager"&&(profile[0]?.role!=="branch_worker"||profile[0]?.is_active!==true))throw Error("branch_manager_profile_invalid");
   if(role==="it"&&profile.length!==0)throw Error("STAGING_IT_must_have_no_operational_profile");
   if(role==="owner"){const ownerStaff=await invoke(tokens.owner,{action:"admin-list-staff"});if(ownerStaff.status!==200||!Array.isArray(ownerStaff.payload?.staff))throw Error("owner_allowlisted_staff_admin_action_denied");emit("P01","PASS","Owner allowlisted staff-administration action verified",{userIdMasked:mask(userId),profileRole:profile[0]?.role??null,profileActive:profile[0]?.is_active??null,ownerAction:"admin-list-staff",ownerActionHttpStatus:ownerStaff.status,staffCount:ownerStaff.payload.staff.length});}
   else if(role==="branchManager")emit("P02","PASS","Branch Manager Auth identity and active branch_worker profile verified",{userIdMasked:mask(userId),profileRole:profile[0]?.role??null,profileActive:profile[0]?.is_active??null});
   else emit("P03","PASS","IT Auth identity verified; no operational admin profile is expected",{userIdMasked:mask(userId),authIdentityVerified:true,adminProfileCount:profile.length,expectedAdminProfileCount:0});
  }
  const memberships=await rows("tenant_memberships",{select:"id,tenant_id,user_id,role,permissions,status",user_id:"eq."+ids.branchManager,status:"eq.active"});
  if(!memberships.length||memberships.some(m=>m.role!=="branch_manager"))throw Error("branch_manager_active_membership_required");
  const assignments=await rows("branch_assignments",{select:"id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",user_id:"eq."+ids.branchManager,employment_status:"eq.active"}),positions=await rows("job_positions",{select:"id,code,is_active",code:"eq.branch_manager",is_active:"eq.true"});
  const branchManagerToday=new Date().toISOString().slice(0,10),valid=assignments.filter(a=>a.starts_on<=branchManagerToday&&(!a.ends_on||a.ends_on>=branchManagerToday));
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
 }catch(e){const pending=specs.find(([id])=>!results.some(x=>x.probeId===id));if(pending)emit(pending[0],"FAIL","Probe stopped: "+(e instanceof Error?e.message:"unknown_error"),{noSecretsLogged:true});for(const [id,role] of specs)if(!results.some(x=>x.probeId===id))emit(id,"BLOCKED","not_run_after_prior_failure",{identity:role});}
 finally{for(const token of Object.values(tokens))try{await revokeLocalSession({baseUrl:base,publicKey,accessToken:token})}catch{}}
 const requiredProbes=results.filter(x=>/^P\d\d$/.test(x.probeId));
 const pass=requiredProbes.filter(x=>x.status==="PASS").length,fail=requiredProbes.filter(x=>x.status==="FAIL").length,blockedCount=requiredProbes.filter(x=>x.status==="BLOCKED").length,ok=pass===9&&fail===0&&blockedCount===0;
 console.log(JSON.stringify({probeId:"SUMMARY",timestamp:new Date().toISOString(),status:ok?"PASS":"FAIL",pass,fail,blocked:blockedCount,skipped:0,required:9,secretValuesPrinted:false}));if(!ok)process.exitCode=1;
}
await main();
