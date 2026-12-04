begin;
create or replace function public.pos_backfill_historical_cash_adjustment_atomic(
 p_adjustment_id uuid,p_approval_id uuid,p_approval_decision_id uuid,
 p_actor_user_id uuid,p_reference text,p_idempotency_key text
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_adjustment public.finance_prior_period_adjustments%rowtype;
 v_sale public.pos_sales%rowtype; v_shift public.pos_shifts%rowtype; v_period public.fiscal_periods%rowtype;
 v_approval public.executive_approval_requests%rowtype;
 v_decision public.executive_approval_decisions%rowtype;
 v_existing public.pos_tender_idempotency_requests%rowtype;
 v_tender_id uuid; v_journal_id uuid; v_fingerprint text; v_response jsonb; v_paid_count integer; v_batch_count integer; v_batch_total bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='POS_HISTORICAL_ADJUSTMENT_SERVICE_ROLE_REQUIRED';end if;
 if p_adjustment_id is null or p_approval_id is null or p_approval_decision_id is null or p_actor_user_id is null
  or length(btrim(coalesce(p_reference,'')))<3 or length(btrim(coalesce(p_idempotency_key,'')))<16 then
  raise exception using errcode='22023',message='POS_HISTORICAL_ADJUSTMENT_INPUT_INVALID';end if;
 select * into v_adjustment from public.finance_prior_period_adjustments where id=p_adjustment_id for update;
 if not found then raise exception using errcode='P0002',message='POS_HISTORICAL_ADJUSTMENT_NOT_FOUND';end if;
 select * into v_approval from public.executive_approval_requests
 where id=p_approval_id and tenant_id=v_adjustment.tenant_id for update;
 if not found or v_approval.entity_type<>'finance_prior_period_adjustment' or v_approval.entity_id<>v_adjustment.id
  or v_approval.category<>'finance_prior_period_adjustment' or v_approval.status<>'approved' or v_approval.decided_by is null
  or v_approval.created_by<>v_adjustment.created_by or v_approval.branch_id<>v_adjustment.branch_id
  or not (v_approval.required_roles @> array['finance_controller']::text[]) or v_approval.allow_self_approval then
  raise exception using errcode='42501',message='POS_HISTORICAL_ADJUSTMENT_APPROVAL_NOT_APPROVED';end if;
 select * into v_decision from public.executive_approval_decisions
 where id=p_approval_decision_id and tenant_id=v_adjustment.tenant_id and approval_id=v_approval.id
  and decision='approve' and actor_user_id=v_approval.decided_by and source_version=v_approval.source_version;
 if not found or v_adjustment.status not in ('approved','posted') or v_adjustment.approved_by<>v_decision.actor_user_id
  or p_actor_user_id=v_decision.actor_user_id
  or (v_adjustment.status='approved' and (
   not exists(select 1 from public.tenant_memberships tm where tm.tenant_id=v_adjustment.tenant_id and tm.user_id=v_decision.actor_user_id and tm.status='active')
   or public.executive_approval_actor_role(v_decision.actor_user_id,v_adjustment.tenant_id,v_adjustment.branch_id,array['finance_controller']::text[]) is null
  )) then
  raise exception using errcode='42501',message='POS_HISTORICAL_ADJUSTMENT_APPROVAL_EVIDENCE_INVALID';end if;
 -- Enforce materiality at the database boundary, not only in workflow preflight.
 -- The approval-limit numeric guard intentionally bounds the cast to 18 digits.
 if v_decision.reason is null or v_decision.reason is distinct from v_approval.decision_reason
  or v_decision.reason !~* '(^|[[:space:];])AGGREGATE_AMOUNT_IDR[[:space:]]*=[[:space:]]*700([[:space:];]|$)'
  or v_decision.reason !~* '(^|[[:space:];])MATERIALITY[[:space:]]*=[[:space:]]*IMMATERIAL([[:space:];]|$)'
  or v_decision.reason !~* '(^|[[:space:];])FINANCIAL_STATEMENTS_ISSUED[[:space:]]*=[[:space:]]*(YES|NO)([[:space:];]|$)'
  or v_decision.reason !~* '(^|[[:space:];])TREATMENT[[:space:]]*=[[:space:]]*ADJUSTMENT_PERIOD_POSTING([[:space:];]|$)'
  or v_decision.reason !~* 'MATERIALITY_BASIS[[:space:]]*=[[:space:]]*[^[:space:]][^[:cntrl:]]{18,}' then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_MATERIALITY_EVIDENCE_INVALID';
 end if;
 select count(*),coalesce(sum(a.amount_idr),0)::bigint into v_batch_count,v_batch_total
 from public.finance_prior_period_adjustments a
 join public.executive_approval_requests r on r.tenant_id=a.tenant_id and r.entity_type='finance_prior_period_adjustment'
  and r.entity_id=a.id and r.category='finance_prior_period_adjustment' and r.status='approved'
  and r.branch_id=a.branch_id and r.created_by=a.created_by
  and r.required_roles @> array['finance_controller']::text[] and not r.allow_self_approval
  and r.created_by<>r.decided_by
 join public.executive_approval_decisions d on d.tenant_id=r.tenant_id and d.approval_id=r.id
  and d.decision='approve' and d.actor_user_id=r.decided_by and d.source_version=r.source_version
 join public.tenant_memberships tm on tm.tenant_id=a.tenant_id and tm.user_id=d.actor_user_id and tm.status='active'
 where a.tenant_id=v_adjustment.tenant_id and a.branch_id=v_adjustment.branch_id
  and a.created_by=v_adjustment.created_by and a.adjustment_period_id=v_adjustment.adjustment_period_id
  and a.posting_date=v_adjustment.posting_date and a.status in ('approved','posted')
  and a.sale_id=any(array['a563f13d-5bfc-4c8a-b5c9-5854e491f2c8'::uuid,'289613a8-29e2-4545-aefb-c5b70e229609'::uuid,
   '10772b2d-c6c0-44f8-b2fe-2e9417a16dbe'::uuid,'9c9c35b1-7455-4f01-ba5c-67855d53d0bf'::uuid,
   '8b0a6dd0-ba2c-4889-a951-95340e31afdf'::uuid,'ba4f1628-b8a2-4652-8748-ab89926f8cbb'::uuid,
   'cbce8b2d-623b-45c8-9754-108903a02df9'::uuid])
  and public.executive_approval_actor_role(d.actor_user_id,a.tenant_id,a.branch_id,array['finance_controller']::text[]) is not null
  and coalesce(case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]{1,18} (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end,0)>=a.amount_idr
  and d.reason=r.decision_reason
  and d.reason ~* '(^|[[:space:];])AGGREGATE_AMOUNT_IDR[[:space:]]*=[[:space:]]*700([[:space:];]|$)'
  and d.reason ~* '(^|[[:space:];])MATERIALITY[[:space:]]*=[[:space:]]*IMMATERIAL([[:space:];]|$)'
  and d.reason ~* '(^|[[:space:];])FINANCIAL_STATEMENTS_ISSUED[[:space:]]*=[[:space:]]*(YES|NO)([[:space:];]|$)'
  and d.reason ~* '(^|[[:space:];])TREATMENT[[:space:]]*=[[:space:]]*ADJUSTMENT_PERIOD_POSTING([[:space:];]|$)'
  and d.reason ~* 'MATERIALITY_BASIS[[:space:]]*=[[:space:]]*[^[:space:]][^[:cntrl:]]{18,}';
 if v_batch_count<>7 or v_batch_total<>700 then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_BATCH_MATERIALITY_GATE_FAILED';
 end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('adjustment_id',p_adjustment_id,'approval_id',p_approval_id,
  'approval_decision_id',p_approval_decision_id,'actor_user_id',p_actor_user_id,'reference',p_reference,
  'posting_date',v_adjustment.posting_date,'adjustment_period_id',v_adjustment.adjustment_period_id)::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(v_adjustment.tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_tender_idempotency_requests
 where tenant_id=v_adjustment.tenant_id and idempotency_key=btrim(p_idempotency_key) for update;
 if found then
  if v_existing.sale_id<>v_adjustment.sale_id or v_existing.payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='POS_HISTORICAL_ADJUSTMENT_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 if v_adjustment.status<>'approved' then raise exception using errcode='55000',message='POS_HISTORICAL_ADJUSTMENT_NOT_APPROVED';end if;
 select * into v_sale from public.pos_sales where id=v_adjustment.sale_id and branch_id=v_adjustment.branch_id for update;
 if not found then raise exception using errcode='P0002',message='POS_HISTORICAL_ADJUSTMENT_SALE_NOT_FOUND';end if;
 select * into v_shift from public.pos_shifts where id=v_sale.shift_id and branch_id=v_adjustment.branch_id for update;
 if not found or v_shift.status<>'closed' or v_shift.expected_cash_idr<>v_sale.total_idr
  or v_shift.counted_cash_idr<>v_sale.total_idr or coalesce(v_shift.cash_variance_idr,0)<>0 then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_SHIFT_RECONCILIATION_MISMATCH';end if;
 if not found or v_sale.cashier_user_id is distinct from p_actor_user_id
  or v_adjustment.created_by is distinct from p_actor_user_id
  or not public.pos_actor_can_access_branch(p_actor_user_id,v_adjustment.tenant_id,v_adjustment.branch_id)
  or v_sale.payment_status<>'paid' or v_sale.payment_method<>'cash'
  or v_sale.total_idr<>v_adjustment.amount_idr or v_sale.business_date<>v_adjustment.original_business_date then
  raise exception using errcode='40001',message='POS_HISTORICAL_ADJUSTMENT_SALE_CHANGED';end if;
 select count(*) into v_paid_count from public.pos_sales where shift_id=v_sale.shift_id and payment_status='paid';
 if v_paid_count<>1 then raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_SHIFT_HAS_OTHER_PAID_SALES';end if;
 select * into v_period from public.fiscal_periods where id=v_adjustment.adjustment_period_id for update;
 if not found or v_period.status<>'open' or v_adjustment.posting_date not between v_period.starts_on and v_period.ends_on then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_PERIOD_NOT_OPEN_OR_DATE_OUTSIDE_PERIOD';end if;
 if exists(select 1 from public.pos_sale_tenders where sale_id=v_sale.id)
  or exists(select 1 from public.pos_sale_receipts where sale_id=v_sale.id)
  or exists(select 1 from public.finance_journal_entries where source_id=v_sale.id)
  or exists(select 1 from public.pos_tender_idempotency_requests where sale_id=v_sale.id) then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_SALE_ALREADY_FINALIZED';end if;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(v_sale.id,v_sale.branch_id,1,'cash',v_sale.total_idr,left(p_reference,120),p_actor_user_id) returning id into v_tender_id;
 insert into public.pos_sale_receipts(sale_id,branch_id,receipt_version,snapshot,created_by)
 values(v_sale.id,v_sale.branch_id,1,jsonb_build_object(
  'sale',to_jsonb(v_sale),
  'items',(select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb) from public.pos_sale_items i where i.sale_id=v_sale.id),
  'tenders',(select coalesce(jsonb_agg(to_jsonb(t) order by t.tender_sequence),'[]'::jsonb) from public.pos_sale_tenders t where t.sale_id=v_sale.id),
  'historical_backfill',jsonb_build_object('reference',p_reference,'business_date',v_adjustment.original_business_date,
   'reason','prior_period_adjustment','adjustment_id',v_adjustment.id,
   'original_period_reference',v_adjustment.original_period_reference,
   'original_fiscal_period_id',v_adjustment.original_fiscal_period_id,
   'adjustment_period_id',v_adjustment.adjustment_period_id,'posting_date',v_adjustment.posting_date,
   'approval_id',v_approval.id,'approval_decision_id',v_decision.id)
 ),p_actor_user_id);
 insert into public.finance_journal_entries(fiscal_period_id,entry_code,branch_id,source_type,source_id,entry_date,
  debit_account,credit_account,amount_idr,description,status,created_by)
 values(v_adjustment.adjustment_period_id,'POSADJ-'||left(v_sale.transaction_code,42),v_sale.branch_id,
  'pos_sale_payment',v_sale.id,v_adjustment.posting_date,'Cash on Hand','Sales Revenue',v_sale.total_idr,
  'Prior-period adjustment for historical POS cash sale '||v_sale.transaction_code||'; original business date '
   ||v_adjustment.original_business_date::text||'; original period '||v_adjustment.original_period_reference,
  'posted',p_actor_user_id) returning id into v_journal_id;
 update public.finance_prior_period_adjustments set status='posted',finance_journal_entry_id=v_journal_id,
  posted_at=now(),updated_at=now() where id=v_adjustment.id and status='approved';
 if not found then raise exception using errcode='40001',message='POS_HISTORICAL_ADJUSTMENT_STATE_CHANGED';end if;
 v_response:=jsonb_build_object('adjustmentId',v_adjustment.id,'approvalId',v_approval.id,
  'approvalDecisionId',v_decision.id,'tenderId',v_tender_id,'journalId',v_journal_id,
  'tenantId',v_adjustment.tenant_id,'branchId',v_adjustment.branch_id,'saleId',v_sale.id,
  'businessDate',v_adjustment.original_business_date,'financeEntryDate',v_adjustment.posting_date,
  'originalPeriodReference',v_adjustment.original_period_reference,
  'fiscalPeriodId',v_adjustment.adjustment_period_id,'allocatedTotalIdr',v_sale.total_idr,
  'remainingIdr',0,'idempotentReplay',false);
 insert into public.pos_tender_idempotency_requests(tenant_id,sale_id,idempotency_key,payload_fingerprint,response)
 values(v_adjustment.tenant_id,v_sale.id,btrim(p_idempotency_key),v_fingerprint,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_historical_cash_prior_period_adjustment_posted','pos_sale_tender',v_tender_id::text,
  jsonb_build_object('tenant_id',v_adjustment.tenant_id,'branch_id',v_adjustment.branch_id,'sale_id',v_sale.id,
   'adjustment_id',v_adjustment.id,'approval_id',v_approval.id,'approval_decision_id',v_decision.id,
   'business_date',v_adjustment.original_business_date,'posting_date',v_adjustment.posting_date,
   'original_period_reference',v_adjustment.original_period_reference,
   'adjustment_period_id',v_adjustment.adjustment_period_id,'amount_idr',v_sale.total_idr));
 return v_response;
end;
$$;

commit;
 then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end,0)>=a.amount_idr
  and d.reason=r.decision_reason
  and d.reason ~* '(^|[[:space:];])AGGREGATE_AMOUNT_IDR[[:space:]]*=[[:space:]]*700([[:space:];]|$)'
  and d.reason ~* '(^|[[:space:];])MATERIALITY[[:space:]]*=[[:space:]]*IMMATERIAL([[:space:];]|$)'
  and d.reason ~* '(^|[[:space:];])FINANCIAL_STATEMENTS_ISSUED[[:space:]]*=[[:space:]]*(YES|NO)([[:space:];]|$)'
  and d.reason ~* '(^|[[:space:];])TREATMENT[[:space:]]*=[[:space:]]*ADJUSTMENT_PERIOD_POSTING([[:space:];]|$)'
  and d.reason ~* 'MATERIALITY_BASIS[[:space:]]*=[[:space:]]*[^[:space:]][^[:cntrl:]]{18,}';
 if v_batch_count<>7 or v_batch_total<>700 then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_BATCH_MATERIALITY_GATE_FAILED';
 end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('adjustment_id',p_adjustment_id,'approval_id',p_approval_id,
  'approval_decision_id',p_approval_decision_id,'actor_user_id',p_actor_user_id,'reference',p_reference,
  'posting_date',v_adjustment.posting_date,'adjustment_period_id',v_adjustment.adjustment_period_id)::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(v_adjustment.tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_tender_idempotency_requests
 where tenant_id=v_adjustment.tenant_id and idempotency_key=btrim(p_idempotency_key) for update;
 if found then
  if v_existing.sale_id<>v_adjustment.sale_id or v_existing.payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='POS_HISTORICAL_ADJUSTMENT_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 if v_adjustment.status<>'approved' then raise exception using errcode='55000',message='POS_HISTORICAL_ADJUSTMENT_NOT_APPROVED';end if;
 select * into v_sale from public.pos_sales where id=v_adjustment.sale_id and branch_id=v_adjustment.branch_id for update;
 if not found then raise exception using errcode='P0002',message='POS_HISTORICAL_ADJUSTMENT_SALE_NOT_FOUND';end if;
 select * into v_shift from public.pos_shifts where id=v_sale.shift_id and branch_id=v_adjustment.branch_id for update;
 if not found or v_shift.status<>'closed' or v_shift.expected_cash_idr<>v_sale.total_idr
  or v_shift.counted_cash_idr<>v_sale.total_idr or coalesce(v_shift.cash_variance_idr,0)<>0 then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_SHIFT_RECONCILIATION_MISMATCH';end if;
 if not found or v_sale.cashier_user_id is distinct from p_actor_user_id
  or v_adjustment.created_by is distinct from p_actor_user_id
  or not public.pos_actor_can_access_branch(p_actor_user_id,v_adjustment.tenant_id,v_adjustment.branch_id)
  or v_sale.payment_status<>'paid' or v_sale.payment_method<>'cash'
  or v_sale.total_idr<>v_adjustment.amount_idr or v_sale.business_date<>v_adjustment.original_business_date then
  raise exception using errcode='40001',message='POS_HISTORICAL_ADJUSTMENT_SALE_CHANGED';end if;
 select count(*) into v_paid_count from public.pos_sales where shift_id=v_sale.shift_id and payment_status='paid';
 if v_paid_count<>1 then raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_SHIFT_HAS_OTHER_PAID_SALES';end if;
 select * into v_period from public.fiscal_periods where id=v_adjustment.adjustment_period_id for update;
 if not found or v_period.status<>'open' or v_adjustment.posting_date not between v_period.starts_on and v_period.ends_on then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_PERIOD_NOT_OPEN_OR_DATE_OUTSIDE_PERIOD';end if;
 if exists(select 1 from public.pos_sale_tenders where sale_id=v_sale.id)
  or exists(select 1 from public.pos_sale_receipts where sale_id=v_sale.id)
  or exists(select 1 from public.finance_journal_entries where source_id=v_sale.id)
  or exists(select 1 from public.pos_tender_idempotency_requests where sale_id=v_sale.id) then
  raise exception using errcode='23514',message='POS_HISTORICAL_ADJUSTMENT_SALE_ALREADY_FINALIZED';end if;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(v_sale.id,v_sale.branch_id,1,'cash',v_sale.total_idr,left(p_reference,120),p_actor_user_id) returning id into v_tender_id;
 insert into public.pos_sale_receipts(sale_id,branch_id,receipt_version,snapshot,created_by)
 values(v_sale.id,v_sale.branch_id,1,jsonb_build_object(
  'sale',to_jsonb(v_sale),
  'items',(select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb) from public.pos_sale_items i where i.sale_id=v_sale.id),
  'tenders',(select coalesce(jsonb_agg(to_jsonb(t) order by t.tender_sequence),'[]'::jsonb) from public.pos_sale_tenders t where t.sale_id=v_sale.id),
  'historical_backfill',jsonb_build_object('reference',p_reference,'business_date',v_adjustment.original_business_date,
   'reason','prior_period_adjustment','adjustment_id',v_adjustment.id,
   'original_period_reference',v_adjustment.original_period_reference,
   'original_fiscal_period_id',v_adjustment.original_fiscal_period_id,
   'adjustment_period_id',v_adjustment.adjustment_period_id,'posting_date',v_adjustment.posting_date,
   'approval_id',v_approval.id,'approval_decision_id',v_decision.id)
 ),p_actor_user_id);
 insert into public.finance_journal_entries(fiscal_period_id,entry_code,branch_id,source_type,source_id,entry_date,
  debit_account,credit_account,amount_idr,description,status,created_by)
 values(v_adjustment.adjustment_period_id,'POSADJ-'||left(v_sale.transaction_code,42),v_sale.branch_id,
  'pos_sale_payment',v_sale.id,v_adjustment.posting_date,'Cash on Hand','Sales Revenue',v_sale.total_idr,
  'Prior-period adjustment for historical POS cash sale '||v_sale.transaction_code||'; original business date '
   ||v_adjustment.original_business_date::text||'; original period '||v_adjustment.original_period_reference,
  'posted',p_actor_user_id) returning id into v_journal_id;
 update public.finance_prior_period_adjustments set status='posted',finance_journal_entry_id=v_journal_id,
  posted_at=now(),updated_at=now() where id=v_adjustment.id and status='approved';
 if not found then raise exception using errcode='40001',message='POS_HISTORICAL_ADJUSTMENT_STATE_CHANGED';end if;
 v_response:=jsonb_build_object('adjustmentId',v_adjustment.id,'approvalId',v_approval.id,
  'approvalDecisionId',v_decision.id,'tenderId',v_tender_id,'journalId',v_journal_id,
  'tenantId',v_adjustment.tenant_id,'branchId',v_adjustment.branch_id,'saleId',v_sale.id,
  'businessDate',v_adjustment.original_business_date,'financeEntryDate',v_adjustment.posting_date,
  'originalPeriodReference',v_adjustment.original_period_reference,
  'fiscalPeriodId',v_adjustment.adjustment_period_id,'allocatedTotalIdr',v_sale.total_idr,
  'remainingIdr',0,'idempotentReplay',false);
 insert into public.pos_tender_idempotency_requests(tenant_id,sale_id,idempotency_key,payload_fingerprint,response)
 values(v_adjustment.tenant_id,v_sale.id,btrim(p_idempotency_key),v_fingerprint,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_historical_cash_prior_period_adjustment_posted','pos_sale_tender',v_tender_id::text,
  jsonb_build_object('tenant_id',v_adjustment.tenant_id,'branch_id',v_adjustment.branch_id,'sale_id',v_sale.id,
   'adjustment_id',v_adjustment.id,'approval_id',v_approval.id,'approval_decision_id',v_decision.id,
   'business_date',v_adjustment.original_business_date,'posting_date',v_adjustment.posting_date,
   'original_period_reference',v_adjustment.original_period_reference,
   'adjustment_period_id',v_adjustment.adjustment_period_id,'amount_idr',v_sale.total_idr));
 return v_response;
end;
$$;

commit;
