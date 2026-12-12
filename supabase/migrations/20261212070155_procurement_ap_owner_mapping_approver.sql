-- Permit a distinct active tenant Owner to approve supplier AP account mappings.
-- Finance Controller approval remains supported; maker-checker and COA validation remain mandatory.
begin;

create or replace function public.procurement_approve_supplier_ap_account_mapping(
  p_mapping_id uuid,
  p_actor_user_id uuid
) returns jsonb
language plpgsql
set search_path = ''
as $function$
declare
  v_mapping public.procurement_ap_finance_account_mappings%rowtype;
  v_expense public.finance_chart_of_accounts%rowtype;
  v_payable public.finance_chart_of_accounts%rowtype;
  v_is_tenant_owner boolean := false;
  v_is_hq_finance_controller boolean := false;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role'
     or p_mapping_id is null or p_actor_user_id is null then
    raise exception using errcode='42501', message='SUPPLIER_AP_MAPPING_SERVICE_ROLE_AND_INPUT_REQUIRED';
  end if;

  select * into v_mapping
  from public.procurement_ap_finance_account_mappings
  where id=p_mapping_id
  for update;

  if not found then
    raise exception using errcode='P0002', message='SUPPLIER_AP_ACCOUNT_MAPPING_NOT_FOUND';
  end if;
  if v_mapping.status <> 'draft' then
    raise exception using errcode='23514', message='SUPPLIER_AP_ACCOUNT_MAPPING_NOT_DRAFT';
  end if;
  if v_mapping.created_by=p_actor_user_id then
    raise exception using errcode='42501', message='INDEPENDENT_SUPPLIER_AP_MAPPING_APPROVER_REQUIRED';
  end if;

  select exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_mapping.tenant_id
      and tm.user_id=p_actor_user_id
      and tm.status='active'
      and tm.role='tenant_owner'
  ) into v_is_tenant_owner;

  select exists(
    select 1
    from public.tenant_memberships tm
    join public.branch_assignments ba on ba.user_id=tm.user_id
    join public.job_positions jp on jp.id=ba.job_position_id
    join public.branches hq on hq.id=ba.branch_id and hq.tenant_id=tm.tenant_id
    where tm.tenant_id=v_mapping.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.permissions @> '["finance"]'::jsonb
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.code='finance_controller' and jp.is_active
      and hq.code='DLC-HQ' and hq.status='active'
  ) into v_is_hq_finance_controller;

  if not v_is_tenant_owner and not v_is_hq_finance_controller then
    raise exception using errcode='42501', message='ACTIVE_TENANT_OWNER_OR_HQ_FINANCE_CONTROLLER_REQUIRED';
  end if;

  select * into v_expense
  from public.finance_chart_of_accounts
  where tenant_id=v_mapping.tenant_id and id=v_mapping.inventory_expense_account_id
    and is_active and is_postable and account_nature='expense';
  if not found or v_mapping.inventory_expense_account is distinct from v_expense.account_code then
    raise exception using errcode='23514', message='SUPPLIER_AP_DEBIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_EXPENSE';
  end if;

  select * into v_payable
  from public.finance_chart_of_accounts
  where tenant_id=v_mapping.tenant_id and id=v_mapping.accounts_payable_account_id
    and is_active and is_postable and account_nature='liability';
  if not found or v_mapping.accounts_payable_account is distinct from v_payable.account_code then
    raise exception using errcode='23514', message='SUPPLIER_AP_CREDIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_LIABILITY';
  end if;

  update public.procurement_ap_finance_account_mappings
  set status='approved', approved_by=p_actor_user_id, approved_at=now(), updated_at=now()
  where id=v_mapping.id;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_account_mapping.approved',
    'procurement_ap_finance_account_mapping',v_mapping.id::text,
    jsonb_build_object('tenant_id',v_mapping.tenant_id,'branch_id',v_mapping.branch_id,
      'created_by',v_mapping.created_by,'approver_type',
      case when v_is_tenant_owner then 'tenant_owner' else 'hq_finance_controller' end,
      'debit_account_id',v_mapping.inventory_expense_account_id,
      'credit_account_id',v_mapping.accounts_payable_account_id));

  return jsonb_build_object('mapping_id',v_mapping.id,'status','approved',
    'approved_by',p_actor_user_id,'created_by',v_mapping.created_by,
    'approver_type',case when v_is_tenant_owner then 'tenant_owner' else 'hq_finance_controller' end);
end
$function$;

revoke all on function public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)
  to service_role;

commit;
