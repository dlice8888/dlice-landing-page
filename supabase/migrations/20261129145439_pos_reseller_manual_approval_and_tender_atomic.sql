-- Reseller-only manual proof, independent approval, and tender allocation.
create table if not exists public.pos_manual_payment_submissions (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 payment_method text not null check (payment_method in ('bank_transfer','qris')),
 amount_idr bigint not null check (amount_idr>0),
 external_reference text not null check (length(btrim(external_reference)) between 1 and 120),
 proof_storage_path text not null check (length(btrim(proof_storage_path)) between 1 and 500),
 submitted_by uuid not null references auth.users(id) on delete restrict,
 idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 120),
 payload_fingerprint text not null check (payload_fingerprint ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key)
);
create index if not exists pos_manual_payment_submissions_sale_idx
 on public.pos_manual_payment_submissions(tenant_id,branch_id,sale_id,created_at desc);
create index if not exists pos_manual_payment_submissions_submitted_by_idx
 on public.pos_manual_payment_submissions(submitted_by,created_at desc);

create table if not exists public.pos_manual_payment_decisions (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 submission_id uuid not null unique references public.pos_manual_payment_submissions(id) on delete restrict,
 decision text not null check (decision in ('approved','rejected')),
 approver_user_id uuid not null references auth.users(id) on delete restrict,
 reason text not null check (length(btrim(reason)) between 8 and 500),
 created_at timestamptz not null default now()
);
create index if not exists pos_manual_payment_decisions_tenant_created_idx
 on public.pos_manual_payment_decisions(tenant_id,created_at desc);
create index if not exists pos_manual_payment_decisions_approver_idx
 on public.pos_manual_payment_decisions(approver_user_id,created_at desc);

create table if not exists public.pos_tender_idempotency_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 idempotency_key text not null,
 payload_fingerprint text not null check(payload_fingerprint ~ '^[0-9a-f]{64}$'),
 response jsonb not null,
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key)
);
create index if not exists pos_tender_idempotency_sale_idx
 on public.pos_tender_idempotency_requests(sale_id);

alter table public.pos_manual_payment_submissions enable row level security;
alter table public.pos_manual_payment_decisions enable row level security;
alter table public.pos_tender_idempotency_requests enable row level security;
drop policy if exists pos_manual_payment_submissions_deny_direct_client_access on public.pos_manual_payment_submissions;
create policy pos_manual_payment_submissions_deny_direct_client_access on public.pos_manual_payment_submissions
 for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_manual_payment_decisions_deny_direct_client_access on public.pos_manual_payment_decisions;
create policy pos_manual_payment_decisions_deny_direct_client_access on public.pos_manual_payment_decisions
 for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_tender_idempotency_requests_deny_direct_client_access on public.pos_tender_idempotency_requests;
create policy pos_tender_idempotency_requests_deny_direct_client_access on public.pos_tender_idempotency_requests
 for all to anon,authenticated using(false) with check(false);
revoke all on public.pos_manual_payment_submissions,public.pos_manual_payment_decisions,public.pos_tender_idempotency_requests from public,anon,authenticated;
grant all on public.pos_manual_payment_submissions,public.pos_manual_payment_decisions,public.pos_tender_idempotency_requests to service_role;

create or replace function public.prevent_pos_manual_payment_ledger_mutation()
returns trigger language plpgsql set search_path=''
as $$ begin raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_LEDGER_IMMUTABLE'; end $$;
revoke all on function public.prevent_pos_manual_payment_ledger_mutation() from public,anon,authenticated,service_role;
drop trigger if exists pos_manual_payment_submissions_immutable on public.pos_manual_payment_submissions;
create trigger pos_manual_payment_submissions_immutable before update or delete on public.pos_manual_payment_submissions
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();
drop trigger if exists pos_manual_payment_decisions_immutable on public.pos_manual_payment_decisions;
create trigger pos_manual_payment_decisions_immutable before update or delete on public.pos_manual_payment_decisions
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();

create or replace function public.pos_submit_manual_payment_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_payment_method text,
 p_amount_idr bigint,p_reference text,p_proof_storage_path text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_account_type text; v_existing public.pos_manual_payment_submissions%rowtype; v_fp text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_payment_method is null or p_payment_method not in ('bank_transfer','qris') or p_amount_idr is null or p_amount_idr<=0
  or p_reference is null or length(btrim(p_reference)) not between 1 and 120
  or p_proof_storage_path is null or length(btrim(p_proof_storage_path)) not between 1 and 500
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_MANUAL_PAYMENT_INPUT_INVALID';
 end if;
 if split_part(p_proof_storage_path,'/',1)<>p_tenant_id::text
  or split_part(p_proof_storage_path,'/',2)<>p_branch_id::text then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_RESELLER_ONLY';end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found or v_sale.payment_status<>'pending' or v_sale.payment_method<>p_payment_method then
  raise exception using errcode='23514',message='POS_MANUAL_PAYMENT_SALE_NOT_PENDING';
 end if;
 if p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_MANUAL_PAYMENT_AMOUNT_MISMATCH';end if;
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'method',p_payment_method,'amount',p_amount_idr,'reference',btrim(p_reference),'proof',btrim(p_proof_storage_path))::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_manual_payment_submissions where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_MANUAL_PAYMENT_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('submissionId',v_existing.id,'tenantId',v_existing.tenant_id,'branchId',v_existing.branch_id,'saleId',v_existing.sale_id,'status','pending','idempotentReplay',true);
 end if;
 insert into public.pos_manual_payment_submissions(tenant_id,branch_id,sale_id,payment_method,amount_idr,external_reference,proof_storage_path,submitted_by,idempotency_key,payload_fingerprint)
 values(p_tenant_id,p_branch_id,p_sale_id,p_payment_method,p_amount_idr,btrim(p_reference),btrim(p_proof_storage_path),p_actor_user_id,btrim(p_idempotency_key),v_fp)
 returning * into v_existing;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_manual_payment_submitted','pos_manual_payment_submission',v_existing.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'method',p_payment_method,'amount_idr',p_amount_idr));
 return jsonb_build_object('submissionId',v_existing.id,'tenantId',p_tenant_id,'branchId',p_branch_id,'saleId',p_sale_id,'status','pending','idempotentReplay',false);
end $$;
revoke all on function public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text) to service_role;

create or replace function public.pos_decide_manual_payment_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_submission_id uuid,p_decision text,p_reason text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_submission public.pos_manual_payment_submissions%rowtype; v_role text; v_decision public.pos_manual_payment_decisions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_MANUAL_PAYMENT_DECISION_INVALID';
 end if;
 select * into v_submission from public.pos_manual_payment_submissions
 where id=p_submission_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found then raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND';end if;
 if v_submission.submitted_by=p_actor_user_id then raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED';end if;
 v_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,
  array['tenant_owner','tenant_admin','branch_manager','finance_manager','finance_head']);
 if v_role is null then raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVER_ROLE_REQUIRED';end if;
 if exists(select 1 from public.pos_manual_payment_decisions where submission_id=p_submission_id) then
  raise exception using errcode='23505',message='POS_MANUAL_PAYMENT_ALREADY_DECIDED';
 end if;
 insert into public.pos_manual_payment_decisions(tenant_id,branch_id,submission_id,decision,approver_user_id,reason)
 values(p_tenant_id,p_branch_id,p_submission_id,p_decision,p_actor_user_id,btrim(p_reason))
 returning * into v_decision;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_manual_payment_'||p_decision,'pos_manual_payment_submission',p_submission_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_submission.sale_id,'reason',btrim(p_reason),'submitter',v_submission.submitted_by,'approver_role',v_role));
 return jsonb_build_object('submissionId',p_submission_id,'decisionId',v_decision.id,'tenantId',p_tenant_id,'branchId',p_branch_id,
  'status',p_decision,'approverUserId',p_actor_user_id);
end $$;
revoke all on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;

create or replace function public.pos_record_tender_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_idempotency_key text,
 p_payment_method text,p_amount_idr bigint,p_provider_event_id text,p_manual_approval_id uuid,p_manual_approved_by uuid,p_reference text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_submission public.pos_manual_payment_submissions%rowtype;
 v_decision public.pos_manual_payment_decisions%rowtype; v_existing public.pos_tender_idempotency_requests%rowtype;
 v_total bigint; v_fp text; v_tender_id uuid; v_sequence smallint; v_response jsonb; v_account_type text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_payment_method is null or p_payment_method not in ('cash','bank_transfer','qris') or p_amount_idr is null or p_amount_idr<=0
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_TENDER_INPUT_INVALID';
 end if;
 if p_provider_event_id is not null then raise exception using errcode='22023',message='POS_TENDER_PROVIDER_EVENT_USE_PROVIDER_RPC';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 select * into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found then raise exception using errcode='P0002',message='POS_SALE_NOT_FOUND';end if;
 if v_sale.payment_method<>p_payment_method then raise exception using errcode='23514',message='POS_TENDER_METHOD_MISMATCH';end if;
 if p_payment_method in ('bank_transfer','qris') then
  if v_account_type is distinct from 'reseller' or p_manual_approval_id is null or p_manual_approved_by is null then
   raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVAL_REQUIRED';
  end if;
  select * into v_submission from public.pos_manual_payment_submissions
   where id=p_manual_approval_id and tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND';end if;
  select * into v_decision from public.pos_manual_payment_decisions
   where submission_id=v_submission.id and tenant_id=p_tenant_id and branch_id=p_branch_id and decision='approved';
  if not found or v_decision.approver_user_id is distinct from p_manual_approved_by
   or v_decision.approver_user_id=v_submission.submitted_by or v_submission.payment_method<>p_payment_method
   or v_submission.amount_idr<>p_amount_idr then
   raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVAL_INVALID';
  end if;
 elsif p_manual_approval_id is not null or p_manual_approved_by is not null then
  raise exception using errcode='22023',message='POS_UNEXPECTED_MANUAL_APPROVAL';
 end if;
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'method',p_payment_method,'amount',p_amount_idr,'manual_approval_id',p_manual_approval_id,'reference',p_reference)::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_tender_idempotency_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_TENDER_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 if v_sale.payment_status not in ('pending','paid') then raise exception using errcode='23514',message='POS_SALE_NOT_TENDERABLE';end if;
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total+p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';end if;
 select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
 returning id into v_tender_id;
 if v_sale.payment_status='pending' then
  update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
 end if;
 select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id;
 if not exists(select 1 from public.pos_sale_receipts where sale_id=p_sale_id) then
  insert into public.pos_sale_receipts(sale_id,branch_id,receipt_version,snapshot,created_by)
  values(p_sale_id,p_branch_id,1,jsonb_build_object('sale',to_jsonb(v_sale),
   'items',(select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb) from public.pos_sale_items i where i.sale_id=p_sale_id),
   'tenders',(select coalesce(jsonb_agg(to_jsonb(t) order by t.tender_sequence),'[]'::jsonb) from public.pos_sale_tenders t where t.sale_id=p_sale_id)),
   p_actor_user_id);
 end if;
 insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
 values('POSPAY-'||left(v_sale.transaction_code,45),p_branch_id,'pos_sale_payment',p_sale_id,current_date,
  case p_payment_method when 'cash' then 'Cash on Hand' when 'bank_transfer' then 'Bank Clearing' else 'QRIS Clearing' end,
  'Sales Revenue',v_sale.total_idr,'POS payment for '||v_sale.transaction_code,'posted',p_actor_user_id)
 on conflict do nothing;
 v_response:=jsonb_build_object('tenderId',v_tender_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'saleId',p_sale_id,
  'paymentStatus',v_sale.payment_status,'allocatedTotalIdr',v_sale.total_idr,'remainingIdr',0);
 insert into public.pos_tender_idempotency_requests(tenant_id,sale_id,idempotency_key,payload_fingerprint,response)
 values(p_tenant_id,p_sale_id,btrim(p_idempotency_key),v_fp,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_tender_recorded','pos_sale_tender',v_tender_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'method',p_payment_method,'amount_idr',p_amount_idr));
 return v_response||jsonb_build_object('idempotentReplay',false);
end $$;
revoke all on function public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text) to service_role;
