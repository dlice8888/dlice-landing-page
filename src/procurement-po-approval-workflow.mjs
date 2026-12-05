/**
 * D07-F05/F06: purchase-order state machine and value/category approval preview.
 * The preview is advisory only. The atomic database RPC re-reads policies and
 * enforces approval limits, versioning and separation of duties.
 */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const req=(v,k)=>{if(typeof v!=="string"||!v.trim())fail("PROCUREMENT_PO_INPUT_REQUIRED",k);return v.trim();};
const fn=(deps,k)=>{if(typeof deps?.[k]!=="function")fail("PROCUREMENT_PO_ADAPTER_REQUIRED",k);return deps[k];};
const amount=(v,k)=>{if(!Number.isSafeInteger(v)||v<0)fail("PROCUREMENT_PO_AMOUNT_INVALID",k);return v;};
const expectedStatus={submit:"submitted",approve:"approved",reject:"rejected",issue:"ordered",cancel:"cancelled"};
const policyRank=(p)=>[Number(p.priority??0),p.branchIds?.length?1:0,p.categoryId&&p.categoryId!=="*"?1:0,p.effectiveFrom];

export function resolvePurchaseOrderApprovalRequirements(input){
 const tenantId=req(input?.tenantId,"tenantId"),branchId=req(input?.branchId,"branchId");
 const asOf=req(input?.asOf,"asOf"),total=amount(input?.totalAmountIdr,"totalAmountIdr");
 if(!Array.isArray(input.lines)||input.lines.length===0)fail("PROCUREMENT_PO_LINES_REQUIRED","Purchase order lines are required");
 const groups=new Map();let sum=0;
 for(const line of input.lines){
  const categoryId=req(line.categoryId,"categoryId"),lineAmount=amount(line.lineTotalIdr,"lineTotalIdr");
  sum+=lineAmount;if(!Number.isSafeInteger(sum))fail("PROCUREMENT_PO_AMOUNT_INVALID","Purchase order total exceeds safe integer");
  groups.set(categoryId,(groups.get(categoryId)||0)+lineAmount);
 }
 if(sum!==total)fail("PROCUREMENT_PO_TOTAL_MISMATCH","Header total must equal the sum of persisted line totals");
 if(!Array.isArray(input.policies))fail("PROCUREMENT_PO_POLICY_SOURCE_REQUIRED","Approved policy snapshot is required for preview");
 const requirements=[];
 for(const [categoryId,categoryAmount] of groups){
  const candidates=input.policies.filter(p=>p&&p.tenantId===tenantId&&p.status==="approved"&&
   (!p.branchIds||p.branchIds.includes(branchId))&&(p.categoryId==="*"||p.categoryId===categoryId)&&
   typeof p.effectiveFrom==="string"&&p.effectiveFrom<=asOf&&(!p.effectiveTo||p.effectiveTo>=asOf)&&
   Number.isSafeInteger(p.minAmountIdr)&&p.minAmountIdr<=categoryAmount&&
   (p.maxAmountIdr==null||(Number.isSafeInteger(p.maxAmountIdr)&&categoryAmount<=p.maxAmountIdr)));
  if(!candidates.length)fail("PROCUREMENT_PO_APPROVAL_POLICY_MISSING","No approved value/category policy covers "+categoryId);
  candidates.sort((a,b)=>{
   const x=policyRank(a),y=policyRank(b);
   return y[0]-x[0]||y[1]-x[1]||y[2]-x[2]||y[3].localeCompare(x[3]);
  });
  const best=candidates[0],rank=policyRank(best);
  const tied=candidates.filter(p=>{const r=policyRank(p);return r.every((v,i)=>v===rank[i]);});
  if(tied.some(p=>p.id!==best.id||p.requiredRole!==best.requiredRole||p.requiredApprovals!==best.requiredApprovals))
   fail("PROCUREMENT_PO_APPROVAL_POLICY_AMBIGUOUS","Conflicting policies have equal precedence for "+categoryId);
  if(!best.id||typeof best.requiredRole!=="string"||!best.requiredRole.trim()||
    !Number.isInteger(best.requiredApprovals)||best.requiredApprovals<1||best.requiredApprovals>2||
    !Number.isSafeInteger(best.policyVersion)||best.policyVersion<1)
   fail("PROCUREMENT_PO_APPROVAL_POLICY_INVALID","Approval policy is incomplete");
  requirements.push(Object.freeze({categoryId,categoryAmountIdr:categoryAmount,policyId:best.id,
   policyVersion:best.policyVersion,requiredRole:best.requiredRole,requiredApprovals:best.requiredApprovals,
   separationOfDuties:true}));
 }
 return Object.freeze({tenantId,branchId,totalAmountIdr:total,asOf,requirements:Object.freeze(requirements),
  approvalCount:Math.max(...requirements.map(r=>r.requiredApprovals)),separationOfDuties:true,advisoryOnly:true});
}

async function transition(input,deps,action){
 const scope={tenantId:req(input?.tenantId,"tenantId"),branchId:req(input?.branchId,"branchId"),
  purchaseOrderId:req(input?.purchaseOrderId,"purchaseOrderId"),actorId:req(input?.actorId,"actorId"),
  idempotencyKey:req(input?.idempotencyKey,"idempotencyKey"),action};
 if(scope.idempotencyKey.length<8||scope.idempotencyKey.length>160)
  fail("PROCUREMENT_PO_IDEMPOTENCY_INVALID","Idempotency key must contain 8–160 characters");
 const expectedVersion=input.expectedVersion;
 if(!Number.isSafeInteger(expectedVersion)||expectedVersion<0)
  fail("PROCUREMENT_PO_VERSION_REQUIRED","Expected PO version is required");
 const decision=action==="approve"?"approve":action==="reject"?"reject":null;
 const reason=input.reason==null?"":String(input.reason).trim();
 if(["approve","reject","cancel"].includes(action)&&reason.length<8)
  fail("PROCUREMENT_PO_REASON_REQUIRED","A reason of at least eight characters is required");
 await fn(deps,"authorizePurchaseOrderAction")(scope);
 const result=await fn(deps,"transitionPurchaseOrderAtomically")({...scope,expectedVersion,decision,reason});
 const statusMatches=result?.status===expectedStatus[action]||
  (action==="approve"&&result?.status==="submitted"&&Number.isInteger(result.approvalCount)&&
   Number.isInteger(result.requiredApprovals)&&result.approvalCount<result.requiredApprovals);
 if(!result||result.tenantId!==scope.tenantId||result.branchId!==scope.branchId||
   result.purchaseOrderId!==scope.purchaseOrderId||!statusMatches||
   result.version!==expectedVersion+1||typeof result.transitionId!=="string"||!result.transitionId||
   typeof result.auditEventId!=="string"||!result.auditEventId)
  fail("PROCUREMENT_PO_TRANSITION_INVALID","Atomic PO transition did not return complete scoped state and audit evidence");
 if(action==="issue"&&(!result.poNumber||!result.issuedAt))
  fail("PROCUREMENT_PO_ISSUE_INCOMPLETE","Ordered PO must return its immutable number and issue timestamp");
 if(action==="approve"&&(!Number.isInteger(result.approvalCount)||result.approvalCount<1||
   result.approvalCount>2||!Number.isInteger(result.requiredApprovals)||result.requiredApprovals<1||
   result.requiredApprovals>2||typeof result.policySnapshotVersion!=="string"||
   !result.policySnapshotVersion||
   (result.status==="approved"&&result.approvalCount<result.requiredApprovals)))
  fail("PROCUREMENT_PO_APPROVAL_EVIDENCE_MISSING","Approval must return policy snapshot and approval count");
 return Object.freeze(result);
}

export const submitPurchaseOrder=(input,deps)=>transition(input,deps,"submit");
export const approvePurchaseOrder=(input,deps)=>transition(input,deps,"approve");
export const rejectPurchaseOrder=(input,deps)=>transition(input,deps,"reject");
export const issuePurchaseOrder=(input,deps)=>transition(input,deps,"issue");
export const cancelPurchaseOrder=(input,deps)=>transition(input,deps,"cancel");
