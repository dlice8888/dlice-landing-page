-- Finalize approved Reseller manual payment as one transaction: decision, tender,
-- payment recognition, immutable receipt, Finance journal and audit.
create or replace function public.pos_decide_manual_payment_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_submission_id uuid,p_decision text,p_reason text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
 v_submission public.pos_manual_payment_submissions%rowtype;
 v_role text;
 v_decision public.pos_manual_payment_decisions%rowtype;
 v_tender jsonb;
 v_receipt_id uuid;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision is null or p_decision not in ('approved','rejected')
  or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_MANUAL_PAYMENT_DECISION_INVALID';
 end if;
 select * into v_submission from public.pos_manual_payment_submissions
 where id=p_submission_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found then
  raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND';
 end if;
 if v_submission.submitted_by=p_actor_user_id then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED';
 end if;
 v_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,
  array['tenant_owner','tenant_admin','branch_manager','finance_manager','finance_head']);
 if v_role is null then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVER_ROLE_REQUIRED';
 end if;
 if exists(select 1 from public.pos_manual_payment_decisions where submission_id=p_submission_id) then
  raise exception using errcode='23505',message='POS_MANUAL_PAYMENT_ALREADY_DECIDED';
 end if;
 insert into public.pos_manual_payment_decisions(tenant_id,branch_id,submission_id,decision,approver_user_id,reason)
 values(p_tenant_id,p_branch_id,p_submission_id,p_decision,p_actor_user_id,btrim(p_reason))
 returning * into v_decision;

 if p_decision='approved' then
  v_tender:=public.pos_record_tender_atomic(
   p_tenant_id=>p_tenant_id,p_branch_id=>p_branch_id,p_actor_user_id=>p_actor_user_id,
   p_sale_id=>v_submission.sale_id,p_idempotency_key=>left('manual-'||v_submission.id::text,120),
   p_payment_method=>v_submission.payment_method,p_amount_idr=>v_submission.amount_idr,
   p_provider_event_id=>null,p_manual_approval_id=>v_submission.id,
   p_manual_approved_by=>p_actor_user_id,p_reference=>v_submission.external_reference
  );
  select id into v_receipt_id from public.pos_sale_receipts
   where sale_id=v_submission.sale_id and branch_id=p_branch_id;
  if v_tender is null or v_tender->>'paymentStatus'<>'paid' or v_receipt_id is null then
   raise exception using errcode='23514',message='POS_MANUAL_PAYMENT_APPROVAL_FINALIZATION_FAILED';
  end if;
 end if;

 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_manual_payment_'||p_decision,'pos_manual_payment_submission',p_submission_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_submission.sale_id,
   'reason',btrim(p_reason),'submitter',v_submission.submitted_by,'approver_role',v_role,
   'decision_id',v_decision.id,'tender_id',v_tender->>'tenderId','receipt_id',v_receipt_id));
 return jsonb_build_object('submissionId',p_submission_id,'decisionId',v_decision.id,
  'tenantId',p_tenant_id,'branchId',p_branch_id,'saleId',v_submission.sale_id,
  'status',p_decision,'paymentStatus',case when p_decision='approved' then 'paid' else 'pending' end,
  'tenderId',v_tender->>'tenderId','receiptId',v_receipt_id,'approverUserId',p_actor_user_id);
end $$;
revoke all on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;
