begin;
create table if not exists public.finance_prior_period_adjustments (
 id uuid primary key default gen_random_uuid(), tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 sale_id uuid not null unique references public.pos_sales(id) on delete restrict,
 original_business_date date not null, original_fiscal_period_id uuid references public.fiscal_periods(id) on delete restrict,
 original_period_reference text not null, adjustment_period_id uuid not null references public.fiscal_periods(id) on delete restrict,
 posting_date date not null, amount_idr bigint not null check(amount_idr>0), reason text not null check(length(btrim(reason))>=8),
 created_by uuid not null references auth.users(id) on delete restrict,
 status text not null default 'submitted' check(status in ('submitted','approved','rejected','posted')),
 approved_by uuid references auth.users(id) on delete restrict, approved_at timestamptz,
 finance_journal_entry_id uuid references public.finance_journal_entries(id) on delete restrict,
 posted_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check((status in ('approved','posted') and approved_by is not null and approved_at is not null) or status in ('submitted','rejected')),
 check((status='posted' and finance_journal_entry_id is not null and posted_at is not null) or status<>'posted')
);
create index if not exists finance_prior_period_adjustments_queue_idx on public.finance_prior_period_adjustments(tenant_id,branch_id,status,created_at);
alter table public.finance_prior_period_adjustments enable row level security;
alter table public.finance_prior_period_adjustments force row level security;
create policy service_role_only on public.finance_prior_period_adjustments for all to service_role using(true) with check(true);
revoke all on public.finance_prior_period_adjustments from public,anon,authenticated;
grant select,insert,update,delete on public.finance_prior_period_adjustments to service_role;
alter table public.executive_approval_policies drop constraint executive_approval_policies_category_check;
alter table public.executive_approval_policies add constraint executive_approval_policies_category_check
 check(category in ('procurement','finance','finance_prior_period_adjustment','hr','branch_ops'));
alter table public.executive_approval_requests drop constraint executive_approval_requests_category_check;
alter table public.executive_approval_requests add constraint executive_approval_requests_category_check
 check(category in ('procurement','finance','finance_prior_period_adjustment','hr','branch_ops'));
insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
select id,'finance_prior_period_adjustment',array['finance_controller']::text[],false from public.tenants
on conflict(tenant_id,category) do nothing;
create or replace function public.trg_seed_executive_approval_policies()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
 values (new.id,'procurement',array['tenant_owner','branch_manager']::text[],false),
 (new.id,'finance',array['tenant_owner']::text[],false),
 (new.id,'finance_prior_period_adjustment',array['finance_controller']::text[],false),
 (new.id,'hr',array['tenant_owner']::text[],false),
 (new.id,'branch_ops',array['tenant_owner','branch_manager']::text[],false)
 on conflict(tenant_id,category) do nothing; return new; end $$;

create or replace function public.enqueue_executive_approval(
 p_tenant_id uuid,p_category text,p_entity_type text,p_entity_id uuid,p_branch_id uuid,p_created_by uuid,p_amount_idr bigint,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $fn$
declare v_policy public.executive_approval_policies%rowtype;v_id uuid;v_source_version bigint;
begin
 select * into v_policy from public.executive_approval_policies where tenant_id=p_tenant_id and category=p_category and enabled;
 if not found then return null;end if;
 if p_entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.purchase_requisitions r
   where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='submitted';
 elsif p_entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.refund_records r
   where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='requested';
 elsif p_entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.hr_payroll_runs r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 elsif p_entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.branch_ops_compliance_checks r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 elsif p_entity_type='finance_prior_period_adjustment' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.finance_prior_period_adjustments r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.branch_id=p_branch_id and r.status='submitted';
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;
 if v_source_version is null then raise exception using errcode='40001',message='APPROVAL_SOURCE_NOT_SUBMITTED_OR_SCOPE_MISMATCH';end if;
 insert into public.executive_approval_requests(tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,reason,
  required_roles,allow_self_approval,source_version,expires_at)
 values(p_tenant_id,p_category,p_entity_type,p_entity_id,p_branch_id,p_created_by,greatest(coalesce(p_amount_idr,0),0),
  left(coalesce(p_reason,''),1000),v_policy.required_roles,v_policy.allow_self_approval,v_source_version,now()+v_policy.expiry_after)
 on conflict(tenant_id,entity_type,entity_id) do update set
  status='pending',created_by=excluded.created_by,amount_idr=excluded.amount_idr,reason=excluded.reason,
  required_roles=excluded.required_roles,allow_self_approval=excluded.allow_self_approval,
  expires_at=excluded.expires_at,claimed_by=null,claimed_at=null,claim_expires_at=null,decided_by=null,decided_at=null,
  decision_reason=null,source_version=excluded.source_version,
  version=public.executive_approval_requests.version+1,updated_at=now()
 where public.executive_approval_requests.status in ('rejected','expired')
 returning id into v_id;
 if v_id is null then select id into v_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type=p_entity_type and entity_id=p_entity_id;end if;
 return v_id;
end $fn$;

create or replace function public.decide_approval(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid,p_decision text,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 a public.executive_approval_requests%rowtype;
 v_role text;v_effective_role text;v_delegator uuid;v_delegator_role text;v_limit bigint;v_updated integer:=0;v_source_version bigint;v_current_source_version bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8 or p_expected_version is null or p_expected_version<1 then
  raise exception using errcode='22023',message='APPROVAL_DECISION_INPUT_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
 where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x
  where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id)) then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))))
  or (a.branch_id is null and v_role is distinct from 'tenant_owner') then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
   where id=a.id returning version into a.version;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then
  raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';
 end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then
  raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';
 end if;
 if a.entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.purchase_requisitions r
   where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.refund_records r
   where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='requested' for update;
 elsif a.entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.hr_payroll_runs r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.branch_ops_compliance_checks r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='finance_prior_period_adjustment' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.finance_prior_period_adjustments r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 end if;
 if v_current_source_version is null or v_current_source_version<>a.source_version then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_VERSION_MISMATCH';
 end if;
 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator
  from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now()>=d.starts_at and now()<d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;
 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id) and tm.status='active'
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status<>'claimed' or a.claimed_by is distinct from p_actor_user_id
   or a.claim_expires_at is null or a.claim_expires_at<=now() then
  raise exception using errcode='42501',message='APPROVAL_CLAIM_REQUIRED';
 end if;
 if a.entity_type='purchase_requisition' then
  -- Reuse the authoritative Procurement transition so its state machine and
  -- domain audit remain intact; the approval request and source change share
  -- this transaction.
  perform public.erp_transition_purchase_requisition(
   a.entity_id,case when p_decision='approve' then 'approved' else 'rejected' end,p_actor_user_id,null
  );
  v_updated:=1;
 elsif a.entity_type='refund_record' then
  update public.refund_records set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   reviewed_by=p_actor_user_id,reviewed_at=now()
  where id=a.entity_id and status='requested';
  get diagnostics v_updated=row_count;
 elsif a.entity_type='hr_payroll_run' then
  if p_decision='approve' then
   -- The existing payroll RPC independently checks creator/generated/submitted actors.
   perform public.hr_approve_payroll_run(a.entity_id,p_actor_user_id);
   v_updated:=1;
  else
   update public.hr_payroll_runs set status='cancelled',updated_at=now()
   where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
   get diagnostics v_updated=row_count;
  end if;
 elsif a.entity_type='branch_ops_compliance_check' then
  update public.branch_ops_compliance_checks set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else approved_by end,
   approved_at=case when p_decision='approve' then now() else approved_at end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 elsif a.entity_type='finance_prior_period_adjustment' then
  update public.finance_prior_period_adjustments set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else null end,
   approved_at=case when p_decision='approve' then now() else null end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and branch_id=a.branch_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;
 if v_updated<>1 then raise exception using errcode='40001',message='APPROVAL_SOURCE_STALE_OR_ALREADY_CHANGED';end if;
 v_source_version:=a.source_version+1;
 update public.executive_approval_requests set status=case when p_decision='approve' then 'approved' else 'rejected' end,
  decided_by=p_actor_user_id,decided_at=now(),decision_reason=left(p_reason,1000),source_version=v_source_version,
  version=version+1,updated_at=now() where id=a.id returning version into a.version;
 insert into public.executive_approval_decisions(tenant_id,approval_id,actor_user_id,decision,reason,source_version,delegated_by)
 values(p_tenant_id,a.id,p_actor_user_id,p_decision,left(p_reason,1000),v_source_version,v_delegator);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.'||p_decision,a.entity_type,a.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'source_version',v_source_version,'delegated_by',v_delegator,'reason',left(p_reason,1000)));
 return jsonb_build_object('approval_id',a.id,'decision',p_decision,'source_version',v_source_version,'version',a.version);
end $$;


create or replace function public.submit_finance_prior_period_adjustment(
 p_tenant_id uuid,p_branch_id uuid,p_sale_id uuid,p_adjustment_period_id uuid,
 p_posting_date date,p_created_by uuid,p_reason text
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_sale public.pos_sales%rowtype; v_shift public.pos_shifts%rowtype; v_period public.fiscal_periods%rowtype;
 v_original_count integer; v_original_period_id uuid; v_original_reference text;
 v_paid_count integer; v_item_count integer; v_adjustment_id uuid; v_approval_id uuid;
 v_existing public.finance_prior_period_adjustments%rowtype;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='FINANCE_ADJUSTMENT_SERVICE_ROLE_REQUIRED';
 end if;
 if p_tenant_id is null or p_branch_id is null or p_sale_id is null or p_adjustment_period_id is null
  or p_posting_date is null or p_created_by is null or length(btrim(coalesce(p_reason,'')))<8 then
  raise exception using errcode='22023',message='FINANCE_ADJUSTMENT_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_created_by and status='active')
  or not public.pos_actor_can_access_branch(p_created_by,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='FINANCE_ADJUSTMENT_CREATOR_MEMBERSHIP_REQUIRED';
 end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id and b.tenant_id=p_tenant_id
 where s.id=p_sale_id and s.branch_id=p_branch_id for update of s;
 if not found then raise exception using errcode='42501',message='FINANCE_ADJUSTMENT_SALE_SCOPE_DENIED';end if;
 if v_sale.cashier_user_id is distinct from p_created_by then raise exception using errcode='42501',message='FINANCE_ADJUSTMENT_CASHIER_ACTOR_MISMATCH';end if;
 if v_sale.payment_status<>'paid' or v_sale.payment_method<>'cash' or v_sale.total_idr<=0 then
  raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_REQUIRES_PAID_CASH_SALE';end if;
 select * into v_shift from public.pos_shifts where id=v_sale.shift_id and branch_id=p_branch_id for update;
 if not found or v_shift.status<>'closed' or v_shift.expected_cash_idr<>v_sale.total_idr
  or v_shift.counted_cash_idr<>v_sale.total_idr or coalesce(v_shift.cash_variance_idr,0)<>0 then
  raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_SHIFT_RECONCILIATION_MISMATCH';end if;
 select count(*) into v_paid_count from public.pos_sales where shift_id=v_sale.shift_id and payment_status='paid';
 if v_paid_count<>1 then raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_SHIFT_HAS_OTHER_PAID_SALES';end if;
 select count(*) into v_item_count from public.pos_sale_items where sale_id=p_sale_id;
 if v_item_count<1 then raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_SALE_ITEMS_MISSING';end if;
 select * into v_existing from public.finance_prior_period_adjustments where sale_id=p_sale_id for update;
 if found then
  if v_existing.tenant_id<>p_tenant_id or v_existing.branch_id<>p_branch_id or v_existing.created_by<>p_created_by
   or v_existing.adjustment_period_id<>p_adjustment_period_id or v_existing.posting_date<>p_posting_date
   or v_existing.reason<>btrim(p_reason) or v_existing.original_business_date<>v_sale.business_date
   or v_existing.status not in ('submitted','approved','posted') then
   raise exception using errcode='23505',message='FINANCE_ADJUSTMENT_SUBMISSION_IDEMPOTENCY_MISMATCH';
  end if;
  select id into v_approval_id from public.executive_approval_requests
   where tenant_id=p_tenant_id and entity_type='finance_prior_period_adjustment' and entity_id=v_existing.id;
  if v_approval_id is null then raise exception using errcode='55000',message='FINANCE_ADJUSTMENT_APPROVAL_REQUEST_MISSING';end if;
  return jsonb_build_object('adjustment_id',v_existing.id,'approval_id',v_approval_id,
   'status',v_existing.status,'adjustment_period_id',v_existing.adjustment_period_id,
   'posting_date',v_existing.posting_date,'original_period_reference',v_existing.original_period_reference,
   'amount_idr',v_existing.amount_idr,'idempotentReplay',true);
 end if;
 if exists(select 1 from public.pos_sale_tenders where sale_id=p_sale_id)
  or exists(select 1 from public.pos_sale_receipts where sale_id=p_sale_id)
  or exists(select 1 from public.finance_journal_entries where source_id=p_sale_id)
  or exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)
 then
  raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_SALE_ALREADY_REPAIRED_OR_SUBMITTED';end if;
 select * into v_period from public.fiscal_periods where id=p_adjustment_period_id for update;
 if not found or v_period.status<>'open' or p_posting_date not between v_period.starts_on and v_period.ends_on then
  raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_PERIOD_NOT_OPEN_OR_DATE_OUTSIDE_PERIOD';end if;
 select count(*),(array_agg(id))[1] into v_original_count,v_original_period_id
 from public.fiscal_periods where v_sale.business_date between starts_on and ends_on;
 if v_original_count>1 then raise exception using errcode='23514',message='FINANCE_ADJUSTMENT_ORIGINAL_PERIOD_AMBIGUOUS';end if;
 if v_original_count=1 then
  select period_code||':'||status into v_original_reference from public.fiscal_periods where id=v_original_period_id;
 else v_original_reference:='NO_ORIGINAL_FISCAL_PERIOD_MATCH';end if;
 insert into public.finance_prior_period_adjustments(tenant_id,branch_id,sale_id,original_business_date,
  original_fiscal_period_id,original_period_reference,adjustment_period_id,posting_date,amount_idr,reason,created_by)
 values(p_tenant_id,p_branch_id,p_sale_id,v_sale.business_date,v_original_period_id,v_original_reference,
  p_adjustment_period_id,p_posting_date,v_sale.total_idr,btrim(p_reason),p_created_by)
 returning id into v_adjustment_id;
 v_approval_id:=public.enqueue_executive_approval(p_tenant_id,'finance_prior_period_adjustment',
  'finance_prior_period_adjustment',v_adjustment_id,p_branch_id,p_created_by,v_sale.total_idr,p_reason);
 if v_approval_id is null then raise exception using errcode='55000',message='FINANCE_ADJUSTMENT_APPROVAL_POLICY_NOT_CONFIGURED';end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_created_by,'finance.prior_period_adjustment.submitted','finance_prior_period_adjustment',v_adjustment_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'approval_id',v_approval_id,
   'adjustment_period_id',p_adjustment_period_id,'posting_date',p_posting_date,'original_business_date',v_sale.business_date,
   'original_period_reference',v_original_reference,'amount_idr',v_sale.total_idr));
 return jsonb_build_object('adjustment_id',v_adjustment_id,'approval_id',v_approval_id,'status','submitted',
  'adjustment_period_id',p_adjustment_period_id,'posting_date',p_posting_date,
  'original_period_reference',v_original_reference,'amount_idr',v_sale.total_idr);
end;
$$;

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
 v_tender_id uuid; v_journal_id uuid; v_fingerprint text; v_response jsonb; v_paid_count integer;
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

revoke all on function public.submit_finance_prior_period_adjustment(uuid,uuid,uuid,uuid,date,uuid,text) from public,anon,authenticated;
grant execute on function public.submit_finance_prior_period_adjustment(uuid,uuid,uuid,uuid,date,uuid,text) to service_role;
revoke all on function public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;
revoke all on function public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text) from public,anon,authenticated;
revoke all on function public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer) to service_role;
commit;
