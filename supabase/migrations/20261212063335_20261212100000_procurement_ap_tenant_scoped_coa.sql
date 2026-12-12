-- Exact-head replay covers tenant COA, AP mapping lifecycle, journal FKs, and final Owner workflow wiring.
begin;

-- Tenant-scoped chart of accounts. Account codes are unique only within a tenant.
create table if not exists public.finance_chart_of_accounts (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  account_code text not null check (account_code ~ '^[A-Z0-9][A-Z0-9._-]{1,39}$'),
  account_name text not null check (length(btrim(account_name)) between 1 and 160),
  account_nature text not null check (account_nature in ('asset','liability','equity','revenue','expense')),
  is_active boolean not null default true,
  is_postable boolean not null default true,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (tenant_id, id),
  unique (tenant_id, account_code)
);

alter table public.finance_chart_of_accounts enable row level security;
revoke all on public.finance_chart_of_accounts from anon, authenticated;
grant select, insert, update, delete on public.finance_chart_of_accounts to service_role;
drop policy if exists service_role_only on public.finance_chart_of_accounts;
create policy service_role_only on public.finance_chart_of_accounts
  for all to service_role using (true) with check (true);

-- The finance-coa-admin Edge Function authenticates the Owner and supplies the verified Auth UID.
-- Account definitions are append-only through this API; changing a referenced account's
-- nature/code cannot silently rewrite historical accounting meaning.
create or replace function public.finance_create_chart_of_account(
  p_tenant_id uuid,
  p_account_code text,
  p_account_name text,
  p_account_nature text,
  p_is_postable boolean,
  p_actor_user_id uuid
) returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := p_actor_user_id;
  v_id uuid;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role'
     or v_actor is null or p_tenant_id is null
     or p_account_code is null or p_account_code !~ '^[A-Z0-9][A-Z0-9._-]{1,39}$'
     or p_account_name is null or length(btrim(p_account_name)) not between 1 and 160
     or p_account_nature not in ('asset','liability','equity','revenue','expense')
     or p_is_postable is null then
    raise exception using errcode='22023', message='INVALID_CHART_OF_ACCOUNT_INPUT';
  end if;

  if not exists (
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=p_tenant_id and tm.user_id=v_actor
      and tm.status='active' and tm.role='tenant_owner'
  ) then
    raise exception using errcode='42501', message='TENANT_OWNER_REQUIRED_FOR_CHART_OF_ACCOUNTS';
  end if;

  insert into public.finance_chart_of_accounts(
    tenant_id,account_code,account_name,account_nature,is_postable,created_by
  ) values (
    p_tenant_id,p_account_code,btrim(p_account_name),p_account_nature,p_is_postable,v_actor
  ) returning id into v_id;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(v_actor,'finance.chart_of_accounts.created','finance_chart_of_account',v_id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'account_code',p_account_code,
      'account_nature',p_account_nature,'is_postable',p_is_postable));

  return v_id;
end
$function$;

revoke all on function public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)
  from public, anon, authenticated;
grant execute on function public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)
  to service_role;

-- Preserve legacy journal rows (some have no branch_id); new AP journal rows must
-- carry tenant and both COA references. Composite FKs prevent cross-tenant account use.
alter table public.finance_journal_entries
  add column if not exists tenant_id uuid,
  add column if not exists debit_account_id uuid,
  add column if not exists credit_account_id uuid;

alter table public.finance_journal_entries
  add constraint finance_journal_entries_tenant_fk
    foreign key (tenant_id) references public.tenants(id) on delete restrict,
  add constraint finance_journal_entries_tenant_debit_account_fk
    foreign key (tenant_id,debit_account_id)
    references public.finance_chart_of_accounts(tenant_id,id) on delete restrict,
  add constraint finance_journal_entries_tenant_credit_account_fk
    foreign key (tenant_id,credit_account_id)
    references public.finance_chart_of_accounts(tenant_id,id) on delete restrict,
  add constraint finance_journal_entries_ap_coa_required_check
    check (source_type <> 'procurement_supplier_invoice'
      or (tenant_id is not null and debit_account_id is not null and credit_account_id is not null));

-- AP mapping keeps account-code snapshots for readability, but IDs are authoritative.
alter table public.procurement_ap_finance_account_mappings
  add column if not exists inventory_expense_account_id uuid,
  add column if not exists accounts_payable_account_id uuid;

alter table public.procurement_ap_finance_account_mappings
  add constraint procurement_ap_mapping_tenant_expense_coa_fk
    foreign key (tenant_id,inventory_expense_account_id)
    references public.finance_chart_of_accounts(tenant_id,id) on delete restrict,
  add constraint procurement_ap_mapping_tenant_payable_coa_fk
    foreign key (tenant_id,accounts_payable_account_id)
    references public.finance_chart_of_accounts(tenant_id,id) on delete restrict,
  add constraint procurement_ap_mapping_approved_coa_required_check
    check (status <> 'approved'
      or (inventory_expense_account_id is not null and accounts_payable_account_id is not null));

create or replace function public.procurement_create_supplier_ap_account_mapping(
 p_tenant_id uuid,p_branch_id uuid,p_inventory_expense_account_id uuid,
 p_accounts_payable_account_id uuid,p_actor_user_id uuid
) returns uuid
language plpgsql security invoker set search_path=''
as $function$
declare
  v_expense public.finance_chart_of_accounts%rowtype;
  v_payable public.finance_chart_of_accounts%rowtype;
  v_id uuid;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role'
     or p_tenant_id is null or p_branch_id is null
     or p_inventory_expense_account_id is null or p_accounts_payable_account_id is null
     or p_actor_user_id is null then
    raise exception using errcode='42501',message='SUPPLIER_AP_MAPPING_SERVICE_ROLE_AND_INPUT_REQUIRED';
  end if;
  if not exists(
    select 1
    from public.tenant_memberships tm
    join public.branch_assignments ba on ba.user_id=tm.user_id
    join public.job_positions jp on jp.id=ba.job_position_id
    join public.branches hq on hq.id=ba.branch_id and hq.tenant_id=tm.tenant_id
    where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.permissions @> '["finance"]'::jsonb
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.code='finance_controller' and jp.is_active
      and hq.code='DLC-HQ' and hq.status='active'
  ) then raise exception using errcode='42501',message='ACTIVE_HQ_FINANCE_CONTROLLER_REQUIRED'; end if;
  if not exists(select 1 from public.branches b
    where b.id=p_branch_id and b.tenant_id=p_tenant_id and b.status='active') then
    raise exception using errcode='23503',message='SUPPLIER_AP_MAPPING_BRANCH_TENANT_MISMATCH';
  end if;
  select * into v_expense from public.finance_chart_of_accounts
  where tenant_id=p_tenant_id and id=p_inventory_expense_account_id
    and is_active and is_postable and account_nature='expense';
  if not found then raise exception using errcode='23514',message='SUPPLIER_AP_DEBIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_EXPENSE'; end if;
  select * into v_payable from public.finance_chart_of_accounts
  where tenant_id=p_tenant_id and id=p_accounts_payable_account_id
    and is_active and is_postable and account_nature='liability';
  if not found then raise exception using errcode='23514',message='SUPPLIER_AP_CREDIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_LIABILITY'; end if;

  insert into public.procurement_ap_finance_account_mappings(
    tenant_id,branch_id,inventory_expense_account,accounts_payable_account,
    inventory_expense_account_id,accounts_payable_account_id,status,created_by
  ) values(
    p_tenant_id,p_branch_id,v_expense.account_code,v_payable.account_code,
    v_expense.id,v_payable.id,'draft',p_actor_user_id
  ) returning id into v_id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_account_mapping.created',
    'procurement_ap_finance_account_mapping',v_id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,
      'debit_account_id',v_expense.id,'credit_account_id',v_payable.id));
  return v_id;
end
$function$;

create or replace function public.procurement_approve_supplier_ap_account_mapping(
 p_mapping_id uuid,p_actor_user_id uuid
) returns jsonb
language plpgsql security invoker set search_path=''
as $function$
declare
  v_mapping public.procurement_ap_finance_account_mappings%rowtype;
  v_expense public.finance_chart_of_accounts%rowtype;
  v_payable public.finance_chart_of_accounts%rowtype;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role'
     or p_mapping_id is null or p_actor_user_id is null then
    raise exception using errcode='42501',message='SUPPLIER_AP_MAPPING_SERVICE_ROLE_AND_INPUT_REQUIRED';
  end if;
  select * into v_mapping from public.procurement_ap_finance_account_mappings
  where id=p_mapping_id for update;
  if not found then raise exception using errcode='P0002',message='SUPPLIER_AP_ACCOUNT_MAPPING_NOT_FOUND'; end if;
  if v_mapping.status<>'draft' then
    raise exception using errcode='23514',message='SUPPLIER_AP_ACCOUNT_MAPPING_NOT_DRAFT';
  end if;
  if v_mapping.created_by=p_actor_user_id then
    raise exception using errcode='42501',message='INDEPENDENT_SUPPLIER_AP_MAPPING_APPROVER_REQUIRED';
  end if;
  if not exists(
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
  ) then raise exception using errcode='42501',message='ACTIVE_HQ_FINANCE_CONTROLLER_REQUIRED'; end if;
  select * into v_expense from public.finance_chart_of_accounts
  where tenant_id=v_mapping.tenant_id and id=v_mapping.inventory_expense_account_id
    and is_active and is_postable and account_nature='expense';
  if not found or v_mapping.inventory_expense_account is distinct from v_expense.account_code then
    raise exception using errcode='23514',message='SUPPLIER_AP_DEBIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_EXPENSE';
  end if;
  select * into v_payable from public.finance_chart_of_accounts
  where tenant_id=v_mapping.tenant_id and id=v_mapping.accounts_payable_account_id
    and is_active and is_postable and account_nature='liability';
  if not found or v_mapping.accounts_payable_account is distinct from v_payable.account_code then
    raise exception using errcode='23514',message='SUPPLIER_AP_CREDIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_LIABILITY';
  end if;
  update public.procurement_ap_finance_account_mappings
  set status='approved',approved_by=p_actor_user_id,approved_at=now(),updated_at=now()
  where id=v_mapping.id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_account_mapping.approved',
    'procurement_ap_finance_account_mapping',v_mapping.id::text,
    jsonb_build_object('tenant_id',v_mapping.tenant_id,'branch_id',v_mapping.branch_id,
      'created_by',v_mapping.created_by,'debit_account_id',v_mapping.inventory_expense_account_id,
      'credit_account_id',v_mapping.accounts_payable_account_id));
  return jsonb_build_object('mapping_id',v_mapping.id,'status','approved',
    'approved_by',p_actor_user_id,'created_by',v_mapping.created_by);
end
$function$;

revoke all on function public.procurement_create_supplier_ap_account_mapping(uuid,uuid,uuid,uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.procurement_create_supplier_ap_account_mapping(uuid,uuid,uuid,uuid,uuid)
  to service_role;
revoke all on function public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)
  to service_role;

-- Approval and posting revalidate current COA status and account nature. Text account
-- values written to the legacy journal columns are immutable display snapshots only.
create or replace function public.procurement_prepare_supplier_ap_journal(
 p_invoice_id uuid,p_fiscal_period_id uuid,p_idempotency_key text,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_period public.fiscal_periods%rowtype;
  v_mapping public.procurement_ap_finance_account_mappings%rowtype;
  v_debit public.finance_chart_of_accounts%rowtype;
  v_credit public.finance_chart_of_accounts%rowtype;
  v_posting public.procurement_ap_postings%rowtype;
  v_entry_id uuid;
  v_entry_ids uuid[];
begin
  if p_invoice_id is null or p_fiscal_period_id is null or p_actor_user_id is null
     or length(coalesce(p_idempotency_key,'')) not between 8 and 160 then
    raise exception using errcode='22023',message='INVALID_SUPPLIER_AP_POSTING_INPUT';
  end if;
  select * into v_invoice from public.procurement_supplier_invoices where id=p_invoice_id for update;
  if not found or v_invoice.status<>'approved' or v_invoice.approved_by is null
     or v_invoice.approved_by=v_invoice.received_by then
    raise exception using errcode='23514',message='INDEPENDENTLY_APPROVED_SUPPLIER_INVOICE_REQUIRED';
  end if;
  if not exists(
    select 1 from public.procurement_invoice_match_lines
    where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id and match_status='matched'
  ) or exists(
    select 1 from public.procurement_invoice_match_lines
    where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id and match_status<>'matched'
  ) then raise exception using errcode='23514',message='THREE_WAY_MATCH_NOT_CLEAN'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_FINANCE_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    where ba.branch_id=v_invoice.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_BRANCH_ASSIGNMENT_REQUIRED'; end if;
  select * into v_period from public.fiscal_periods where id=p_fiscal_period_id for update;
  if not found or v_period.status<>'open'
     or v_period.starts_on>v_invoice.invoice_date or v_period.ends_on<v_invoice.invoice_date then
    raise exception using errcode='23514',message='OPEN_FISCAL_PERIOD_REQUIRED';
  end if;
  select * into v_mapping
  from public.procurement_ap_finance_account_mappings
  where tenant_id=v_invoice.tenant_id and branch_id=v_invoice.branch_id
    and status='approved' and approved_by is not null;
  if not found or v_mapping.inventory_expense_account_id is null
     or v_mapping.accounts_payable_account_id is null then
    raise exception using errcode='P0002',message='APPROVED_TENANT_SCOPED_SUPPLIER_AP_COA_MAPPING_REQUIRED';
  end if;

  select * into v_debit from public.finance_chart_of_accounts
  where tenant_id=v_invoice.tenant_id and id=v_mapping.inventory_expense_account_id
    and is_active and is_postable and account_nature='expense';
  if not found then
    raise exception using errcode='23514',message='SUPPLIER_AP_DEBIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_EXPENSE';
  end if;
  if v_mapping.inventory_expense_account is distinct from v_debit.account_code then
    raise exception using errcode='23514',message='SUPPLIER_AP_DEBIT_ACCOUNT_CODE_SNAPSHOT_MISMATCH';
  end if;
  select * into v_credit from public.finance_chart_of_accounts
  where tenant_id=v_invoice.tenant_id and id=v_mapping.accounts_payable_account_id
    and is_active and is_postable and account_nature='liability';
  if not found then
    raise exception using errcode='23514',message='SUPPLIER_AP_CREDIT_ACCOUNT_MUST_BE_ACTIVE_POSTABLE_LIABILITY';
  end if;
  if v_mapping.accounts_payable_account is distinct from v_credit.account_code then
    raise exception using errcode='23514',message='SUPPLIER_AP_CREDIT_ACCOUNT_CODE_SNAPSHOT_MISMATCH';
  end if;

  select * into v_posting
  from public.procurement_ap_postings
  where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id
  for update;
  if found then
    if v_posting.idempotency_key is distinct from p_idempotency_key
       or v_posting.amount_idr<>v_invoice.total_idr then
      raise exception using errcode='23505',message='SUPPLIER_AP_POSTING_IDEMPOTENCY_CONFLICT';
    end if;
    return jsonb_build_object('posting_id',v_posting.id,'status',v_posting.status,
      'finance_entry_ids',v_posting.finance_entry_ids,'created',false);
  end if;

  insert into public.procurement_ap_postings(
    tenant_id,branch_id,invoice_id,fiscal_period_id,status,idempotency_key,
    amount_idr,prepared_by
  ) values(v_invoice.tenant_id,v_invoice.branch_id,v_invoice.id,p_fiscal_period_id,'draft',
    p_idempotency_key,v_invoice.total_idr,p_actor_user_id)
  returning * into v_posting;
  v_entry_ids:='{}';
  insert into public.finance_journal_entries(
    tenant_id,entry_code,fiscal_period_id,branch_id,source_type,source_id,entry_date,
    debit_account_id,credit_account_id,debit_account,credit_account,
    amount_idr,description,status,created_by
  ) values(
    v_invoice.tenant_id,'AP-'||replace(v_invoice.id::text,'-',''),p_fiscal_period_id,v_invoice.branch_id,
    'procurement_supplier_invoice',v_invoice.id,v_invoice.invoice_date,
    v_debit.id,v_credit.id,v_debit.account_code,v_credit.account_code,
    v_invoice.total_idr,'Supplier invoice AP for '||v_invoice.supplier_invoice_number,
    'draft',p_actor_user_id
  ) returning id into v_entry_id;
  v_entry_ids:=array_append(v_entry_ids,v_entry_id);
  update public.procurement_ap_postings
  set finance_entry_ids=v_entry_ids,updated_at=now()
  where id=v_posting.id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_journal.draft_created',
    'procurement_ap_posting',v_posting.id::text,
    jsonb_build_object('tenant_id',v_invoice.tenant_id,'branch_id',v_invoice.branch_id,
      'invoice_id',v_invoice.id,'amount_idr',v_invoice.total_idr,
      'fiscal_period_id',p_fiscal_period_id,'finance_entry_ids',v_entry_ids,
      'debit_account_id',v_debit.id,'credit_account_id',v_credit.id,
      'idempotency_key',p_idempotency_key));
  return jsonb_build_object('posting_id',v_posting.id,'status','draft',
    'finance_entry_ids',v_entry_ids,'created',true);
end
$function$;

create or replace function public.procurement_finalize_supplier_ap_journal(
 p_posting_id uuid,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare
  v_posting public.procurement_ap_postings%rowtype;
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_entry_count integer;
begin
  if p_posting_id is null or p_actor_user_id is null then
    raise exception using errcode='22023',message='INVALID_SUPPLIER_AP_FINALIZATION';
  end if;
  select * into v_posting from public.procurement_ap_postings where id=p_posting_id for update;
  if not found then
    raise exception using errcode='P0002',message='SUPPLIER_AP_POSTING_NOT_FOUND';
  end if;
  if v_posting.status='posted' then
    if v_posting.posted_by=p_actor_user_id then
      return jsonb_build_object('posting_id',v_posting.id,'status','posted',
        'invoice_id',v_posting.invoice_id,'finance_entry_ids',v_posting.finance_entry_ids,
        'posted_at',v_posting.posted_at,'created',false);
    end if;
    raise exception using errcode='23514',message='SUPPLIER_AP_POSTING_ALREADY_FINALIZED';
  end if;
  if v_posting.status<>'draft' then
    raise exception using errcode='23514',message='SUPPLIER_AP_POSTING_NOT_DRAFT';
  end if;
  if v_posting.prepared_by=p_actor_user_id then
    raise exception using errcode='42501',message='INDEPENDENT_SUPPLIER_AP_POSTER_REQUIRED';
  end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_posting.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_FINANCE_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_posting.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    join public.job_positions jp on jp.id=ba.job_position_id
    where ba.branch_id=v_posting.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.code in ('finance_controller','finance_clerk') and jp.is_active
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_BRANCH_FINANCE_ASSIGNMENT_REQUIRED'; end if;
  select * into v_invoice
  from public.procurement_supplier_invoices
  where tenant_id=v_posting.tenant_id and id=v_posting.invoice_id
  for update;
  if not found or v_invoice.status<>'approved' or v_invoice.approved_by is null
     or v_invoice.approved_by=v_posting.prepared_by
     or v_invoice.approved_by=p_actor_user_id then
    raise exception using errcode='23514',message='SUPPLIER_AP_INDEPENDENT_APPROVAL_REQUIRED';
  end if;
  if exists(
    select 1 from public.fiscal_periods p
    where p.id=v_posting.fiscal_period_id and p.status<>'open'
  ) or not exists (
    select 1 from public.fiscal_periods p
    where p.id=v_posting.fiscal_period_id
      and p.status='open' and p.starts_on<=v_invoice.invoice_date and p.ends_on>=v_invoice.invoice_date
  ) then raise exception using errcode='23514',message='OPEN_FISCAL_PERIOD_REQUIRED'; end if;

  -- Recheck COA status and nature at posting time, not only when draft is prepared.
  select count(*) into v_entry_count
  from public.finance_journal_entries e
  join public.finance_chart_of_accounts debit
    on debit.tenant_id=e.tenant_id and debit.id=e.debit_account_id
   and debit.is_active and debit.is_postable and debit.account_nature='expense'
  join public.finance_chart_of_accounts credit
    on credit.tenant_id=e.tenant_id and credit.id=e.credit_account_id
   and credit.is_active and credit.is_postable and credit.account_nature='liability'
  join public.procurement_ap_finance_account_mappings m
    on m.tenant_id=v_posting.tenant_id and m.branch_id=v_posting.branch_id
   and m.status='approved'
   and m.inventory_expense_account_id=debit.id
   and m.accounts_payable_account_id=credit.id
   and m.inventory_expense_account=debit.account_code
   and m.accounts_payable_account=credit.account_code
  where e.id=any(v_posting.finance_entry_ids)
    and e.tenant_id=v_posting.tenant_id
    and e.status='draft'
    and e.source_type='procurement_supplier_invoice'
    and e.source_id=v_invoice.id
    and e.branch_id=v_invoice.branch_id
    and e.fiscal_period_id=v_posting.fiscal_period_id
    and e.amount_idr=v_posting.amount_idr
    and e.debit_account=debit.account_code
    and e.credit_account=credit.account_code;
  if v_entry_count<>cardinality(v_posting.finance_entry_ids) or v_entry_count<>1 then
    raise exception using errcode='23514',message='SUPPLIER_AP_JOURNAL_OR_TENANT_COA_NOT_RECONCILED';
  end if;
  update public.finance_journal_entries set status='posted'
  where id=any(v_posting.finance_entry_ids);
  update public.procurement_ap_postings
  set status='posted',posted_by=p_actor_user_id,posted_at=now(),updated_at=now()
  where id=v_posting.id;
  update public.procurement_supplier_invoices
  set status='posted',posted_at=now()
  where tenant_id=v_posting.tenant_id and id=v_invoice.id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_journal.posted',
    'procurement_ap_posting',v_posting.id::text,
    jsonb_build_object('tenant_id',v_posting.tenant_id,'branch_id',v_posting.branch_id,
      'invoice_id',v_invoice.id,'amount_idr',v_posting.amount_idr,
      'prepared_by',v_posting.prepared_by,'finance_entry_ids',v_posting.finance_entry_ids));
  return jsonb_build_object('posting_id',v_posting.id,'status','posted',
    'invoice_id',v_invoice.id,'invoice_status','posted',
    'finance_entry_ids',v_posting.finance_entry_ids);
end
$function$;

revoke all on function public.procurement_finalize_supplier_ap_journal(uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.procurement_finalize_supplier_ap_journal(uuid,uuid)
  to service_role;

revoke all on function public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)
  from public,anon,authenticated;
grant execute on function public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)
  to service_role;

commit;
