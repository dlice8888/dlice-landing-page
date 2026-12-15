-- QA-only single-owner technical approval for the fixed Staging P2P fixture.
-- Production policy approval continues to require an independent Tenant Owner.
create or replace function public.procurement_approve_qa_purchase_order_approval_policy(
  p_policy_id uuid,
  p_actor_user_id uuid,
  p_technical_evidence jsonb
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_policy public.procurement_purchase_order_approval_policies%rowtype;
  v_branch_code text;
  v_required_evidence jsonb := jsonb_build_object(
    'mode','single_owner_technical_acceptance',
    'commit_sha','569b0cdf224be2e15e0b348577841b676bb6b3c0',
    'quality_run_id',49591976097,
    'replay_run_id',49591975904,
    'feature_acceptance_run_id',49591976728,
    'checks',jsonb_build_array(
      'quality_checks_pass',
      'disposable_migration_replay_pass',
      'pgtap_12_assertions_pass',
      'feature_acceptance_pass',
      'acl_checks_pass'
    )
  );
begin
  if p_policy_id is null or p_actor_user_id is null
     or p_technical_evidence is null
     or not (p_technical_evidence @> v_required_evidence) then
    raise exception using errcode='22023',message='PROCUREMENT_QA_TECHNICAL_EVIDENCE_INVALID';
  end if;

  select * into v_policy
  from public.procurement_purchase_order_approval_policies p
  where p.id=p_policy_id
  for update;
  if not found then
    raise exception using errcode='P0002',message='PROCUREMENT_PO_POLICY_NOT_FOUND';
  end if;

  select b.code into v_branch_code
  from public.branches b
  where b.id=v_policy.branch_id
    and b.tenant_id=v_policy.tenant_id
    and b.status='active';
  if v_branch_code is distinct from 'STAGING-OPS-01'
     or v_policy.tenant_id is distinct from '00000000-0000-4000-8000-000000000001'::uuid then
    raise exception using errcode='42501',message='PROCUREMENT_QA_POLICY_SCOPE_DENIED';
  end if;

  if not exists (
    select 1
    from public.tenant_memberships tm
    join public.admin_profiles ap on ap.user_id=tm.user_id
    where tm.tenant_id=v_policy.tenant_id
      and tm.user_id=p_actor_user_id
      and tm.status='active'
      and tm.role='tenant_owner'
      and ap.role='owner'
      and ap.is_active=true
  ) then
    raise exception using errcode='42501',message='PROCUREMENT_QA_ACTIVE_OWNER_REQUIRED';
  end if;

  if v_policy.created_by is distinct from p_actor_user_id then
    raise exception using errcode='42501',message='PROCUREMENT_QA_POLICY_CREATOR_REQUIRED';
  end if;
  if v_policy.status<>'draft' then
    raise exception using errcode='23514',message='PROCUREMENT_PO_POLICY_NOT_DRAFT';
  end if;
  if v_policy.category_id<>'ingredients'
     or v_policy.min_amount_idr>1050
     or (v_policy.max_amount_idr is not null and v_policy.max_amount_idr<1050)
     or v_policy.required_role<>'finance'
     or v_policy.required_approvals<>1
     or v_policy.effective_from>now()
     or (v_policy.effective_to is not null and v_policy.effective_to<now()) then
    raise exception using errcode='23514',message='PROCUREMENT_QA_POLICY_TERMS_MISMATCH';
  end if;

  update public.procurement_purchase_order_approval_policies
  set status='approved',approved_by=p_actor_user_id,approved_at=now(),updated_at=now()
  where id=v_policy.id
  returning * into v_policy;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(
    p_actor_user_id,
    'procurement.purchase_order_policy.qa_technical_approved',
    'purchase_order_approval_policy',
    v_policy.id::text,
    jsonb_build_object(
      'tenant_id',v_policy.tenant_id,
      'branch_id',v_policy.branch_id,
      'policy_version',v_policy.policy_version,
      'approval_mode','single_owner_technical_acceptance',
      'same_actor_creator_and_approver',true,
      'production_approval_rule_unchanged',true,
      'technical_evidence',p_technical_evidence
    )
  );

  return jsonb_build_object(
    'policy_id',v_policy.id,
    'status',v_policy.status,
    'approved_by',v_policy.approved_by,
    'policy_version',v_policy.policy_version,
    'approval_mode','single_owner_technical_acceptance',
    'qa_scope_only',true
  );
end;
$$;

revoke all on function public.procurement_approve_qa_purchase_order_approval_policy(uuid,uuid,jsonb)
  from public,anon,authenticated;
grant execute on function public.procurement_approve_qa_purchase_order_approval_policy(uuid,uuid,jsonb)
  to service_role;
