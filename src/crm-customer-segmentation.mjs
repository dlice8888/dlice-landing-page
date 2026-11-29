/**
 * D10-F03: deterministic tenant-scoped CRM customer segmentation.
 *
 * Segments are derived only from reconciled financial closes, processed refunds,
 * immutable loyalty ledger entries, and the latest purpose-specific consent event.
 * Marketing eligibility is calculated separately from segment membership.
 */
const fail=(code,message)=>{const e=new Error(message);e.code=code;throw e;};
const required=(value,field)=>{if(typeof value!=="string"||!value.trim())fail("CRM_SEGMENT_INPUT_REQUIRED",field);return value.trim();};
const adapter=(deps,name)=>{if(typeof deps?.[name]!=="function")fail("CRM_SEGMENT_ADAPTER_REQUIRED",name);return deps[name];};
const integer=(value,field,{min=0}={})=>{if(!Number.isSafeInteger(value)||value<min)fail("CRM_SEGMENT_VALUE_INVALID",field);return value;};
const DATE_FIELDS=new Set(["first_paid_at","last_paid_at"]);
const NUMBER_FIELDS=new Set(["lifetime_value_idr","reconciled_order_count","net_loyalty_points","days_since_last_paid"]);
const ENUM_FIELDS=new Set(["marketing_consent","branch_id","customer_status"]);
const FIELD_SET=new Set([...DATE_FIELDS,...NUMBER_FIELDS,...ENUM_FIELDS]);
const OPS_BY_FIELD={
 lifetime_value_idr:new Set(["eq","ne","gt","gte","lt","lte","between"]),
 reconciled_order_count:new Set(["eq","ne","gt","gte","lt","lte","between"]),
 net_loyalty_points:new Set(["eq","ne","gt","gte","lt","lte","between"]),
 days_since_last_paid:new Set(["eq","ne","gt","gte","lt","lte","between","is_null"]),
 first_paid_at:new Set(["eq","ne","gt","gte","lt","lte","is_null"]),
 last_paid_at:new Set(["eq","ne","gt","gte","lt","lte","is_null"]),
 marketing_consent:new Set(["eq","ne","in"]),
 branch_id:new Set(["eq","ne","in","is_null"]),
 customer_status:new Set(["eq","ne","in"])
};
const scalar=(field,value)=>{
 if(NUMBER_FIELDS.has(field))return integer(value,field);
 if(DATE_FIELDS.has(field)){
  if(value===null)return null;
  const t=Date.parse(value);if(!Number.isFinite(t))fail("CRM_SEGMENT_DATE_INVALID",field);return new Date(t).toISOString();
 }
 if(typeof value!=="string"||value.length>160)fail("CRM_SEGMENT_ENUM_INVALID",field);
 if(field==="marketing_consent"&&!["granted","withdrawn","unknown"].includes(value))fail("CRM_SEGMENT_CONSENT_INVALID",field);
 return value;
};
export function validateCustomerSegmentRule(rule){
 if(!rule||typeof rule!=="object"||Array.isArray(rule))fail("CRM_SEGMENT_RULE_INVALID","Rule must be an object");
 const field=rule.field,op=rule.op;
 if(typeof field!=="string"||!FIELD_SET.has(field))fail("CRM_SEGMENT_FIELD_UNSUPPORTED","Unsupported segment field");
 if(typeof op!=="string"||!OPS_BY_FIELD[field].has(op))fail("CRM_SEGMENT_OPERATOR_UNSUPPORTED","Unsupported operator for field");
 if(op==="is_null"){
  if(typeof rule.value!=="boolean")fail("CRM_SEGMENT_RULE_VALUE_INVALID","is_null requires a boolean value");
  return Object.freeze({field,op,value:rule.value});
 }
 if(op==="between"){
  if(!Array.isArray(rule.value)||rule.value.length!==2)fail("CRM_SEGMENT_RULE_VALUE_INVALID","between requires two values");
  const low=scalar(field,rule.value[0]),high=scalar(field,rule.value[1]);
  if(low===null||high===null||low>high)fail("CRM_SEGMENT_RULE_RANGE_INVALID","between lower bound must not exceed upper bound");
  return Object.freeze({field,op,value:Object.freeze([low,high])});
 }
 if(op==="in"){
  if(!Array.isArray(rule.value)||rule.value.length<1||rule.value.length>50)fail("CRM_SEGMENT_RULE_VALUE_INVALID","in requires 1–50 values");
  const values=[...new Set(rule.value.map(v=>scalar(field,v)))];
  return Object.freeze({field,op,value:Object.freeze(values)});
 }
 return Object.freeze({field,op,value:scalar(field,rule.value)});
}
const evaluateRule=(metrics,rule)=>{
 const actual=metrics[rule.field];
 if(rule.op==="is_null")return (actual===null||actual===undefined)===rule.value;
 if(actual===null||actual===undefined)return false;
 const normalized=DATE_FIELDS.has(rule.field)?Date.parse(actual):actual;
 switch(rule.op){
  case "eq":return normalized===(DATE_FIELDS.has(rule.field)?Date.parse(rule.value):rule.value);
  case "ne":return normalized!==(DATE_FIELDS.has(rule.field)?Date.parse(rule.value):rule.value);
  case "gt":return normalized>(DATE_FIELDS.has(rule.field)?Date.parse(rule.value):rule.value);
  case "gte":return normalized>=(DATE_FIELDS.has(rule.field)?Date.parse(rule.value):rule.value);
  case "lt":return normalized<(DATE_FIELDS.has(rule.field)?Date.parse(rule.value):rule.value);
  case "lte":return normalized<=(DATE_FIELDS.has(rule.field)?Date.parse(rule.value):rule.value);
  case "between":{
   const low=DATE_FIELDS.has(rule.field)?Date.parse(rule.value[0]):rule.value[0];
   const high=DATE_FIELDS.has(rule.field)?Date.parse(rule.value[1]):rule.value[1];
   return normalized>=low&&normalized<=high;
  }
  case "in":return rule.value.some(v=>normalized===(DATE_FIELDS.has(rule.field)?Date.parse(v):v));
  default:fail("CRM_SEGMENT_OPERATOR_UNSUPPORTED",rule.op);
 }
};
export function evaluateCustomerSegment(input){
 const tenantId=required(input?.tenantId,"tenantId"),customer=input?.customer,metrics=input?.metrics;
 if(!customer||customer.tenantId!==tenantId||!customer.id)fail("CRM_SEGMENT_CUSTOMER_SCOPE_MISMATCH","Customer must belong to requested tenant");
 if(customer.status!=="active")return Object.freeze({matched:false,reason:"CUSTOMER_NOT_ACTIVE",marketingEligible:false});
 if(!metrics||metrics.tenantId!==tenantId||metrics.customerId!==customer.id||metrics.reconciled!==true)
  fail("CRM_SEGMENT_METRICS_UNRECONCILED","Metrics must be reconciled and match the tenant/customer");
 const rules=input.rules;
 if(!Array.isArray(rules)||rules.length<1||rules.length>30)fail("CRM_SEGMENT_RULES_REQUIRED","A segment requires 1–30 rules");
 const mode=input.matchMode??"all";
 if(!["all","any"].includes(mode))fail("CRM_SEGMENT_MATCH_MODE_INVALID","matchMode must be all or any");
 const normalized=rules.map(validateCustomerSegmentRule);
 const matched=mode==="all"?normalized.every(r=>evaluateRule(metrics,r)):normalized.some(r=>evaluateRule(metrics,r));
 const marketingEligible=metrics.marketing_consent==="granted";
 return Object.freeze({matched,reason:matched?"MATCHED":"RULES_NOT_MATCHED",marketingEligible,
  tenantId,customerId:customer.id,sourceRevision:required(metrics.sourceRevision,"sourceRevision")});
}
/**
 * Atomically rebuild one segment's complete membership snapshot.
 * Required adapters share the same tenant transaction: authorize, loadSegment,
 * findRefreshByIdempotencyKey, loadSegmentCustomers, loadReconciledCustomerMetrics,
 * replaceSegmentMembershipSnapshot, appendAudit.
 */
export async function refreshCustomerSegment(input,deps){
 const scope=Object.freeze({tenantId:required(input?.tenantId,"tenantId"),segmentId:required(input?.segmentId,"segmentId"),
  actorId:required(input?.actorId,"actorId"),idempotencyKey:required(input?.idempotencyKey,"idempotencyKey"),
  action:"crm.customer_segment.refresh"});
 return adapter(deps,"withTenantTransaction")(scope,async tx=>{
  if(!tx)fail("CRM_SEGMENT_TRANSACTION_REQUIRED","A database transaction is required");
  await adapter(deps,"authorize")(tx,scope);
  const prior=await adapter(deps,"findRefreshByIdempotencyKey")(tx,scope);
  if(prior)return Object.freeze({status:"duplicate",snapshotId:prior.id,matchedCount:prior.matchedCount});
  const segment=await adapter(deps,"loadSegmentForUpdate")(tx,scope);
  if(!segment||segment.tenantId!==scope.tenantId||segment.id!==scope.segmentId)
   fail("CRM_SEGMENT_NOT_FOUND","Segment not found in tenant scope");
  if(segment.status!=="active")fail("CRM_SEGMENT_NOT_ACTIVE","Only active segments can be refreshed");
  const rules=segment.rules;
  if(!Array.isArray(rules)||rules.length<1)fail("CRM_SEGMENT_RULES_REQUIRED","Segment rules are missing");
  const customers=await adapter(deps,"loadActiveSegmentCustomers")(tx,scope);
  if(!Array.isArray(customers))fail("CRM_SEGMENT_CUSTOMERS_INVALID","Customer source must be an array");
  const seen=new Set(),members=[];
  for(const customer of customers){
   if(!customer||customer.tenantId!==scope.tenantId||!customer.id)fail("CRM_SEGMENT_CUSTOMER_SCOPE_MISMATCH","Customer source crossed tenant boundary");
   if(seen.has(customer.id))fail("CRM_SEGMENT_DUPLICATE_CUSTOMER","Customer source contains duplicates");
   seen.add(customer.id);
   if(customer.status!=="active")continue;
   const metrics=await adapter(deps,"loadReconciledCustomerMetrics")(tx,{...scope,customerId:customer.id});
   if(!metrics)continue;
   const decision=evaluateCustomerSegment({tenantId:scope.tenantId,customer,metrics,rules,matchMode:segment.matchMode});
   if(decision.matched)members.push({tenantId:scope.tenantId,segmentId:scope.segmentId,customerId:customer.id,
    sourceRevision:decision.sourceRevision,marketingEligible:decision.marketingEligible});
  }
  const sourceRevision=required(await adapter(deps,"computeSegmentSourceRevision")(tx,scope), "sourceRevision");
  const saved=await adapter(deps,"replaceSegmentMembershipSnapshot")(tx,{...scope,sourceRevision,members,
   evaluatedCustomerCount:seen.size,matchedCount:members.length,ruleVersion:segment.ruleVersion});
  if(!saved?.id||saved.tenantId!==scope.tenantId||saved.segmentId!==scope.segmentId||
     saved.matchedCount!==members.length||saved.sourceRevision!==sourceRevision)
   fail("CRM_SEGMENT_SNAPSHOT_PERSIST_FAILED","Segment membership snapshot did not persist exactly");
  await adapter(deps,"appendAudit")(tx,{...scope,action:"crm.customer_segment.refreshed",
   entityType:"crm_customer_segment_snapshots",entityId:saved.id,
   metadata:{evaluatedCustomerCount:seen.size,matchedCount:members.length,sourceRevision,ruleVersion:segment.ruleVersion}});
  return Object.freeze({status:"refreshed",snapshotId:saved.id,evaluatedCustomerCount:seen.size,
   matchedCount:members.length,sourceRevision});
 });
}
