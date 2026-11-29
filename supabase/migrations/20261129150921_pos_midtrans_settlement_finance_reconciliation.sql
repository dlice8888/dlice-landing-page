alter table public.payment_settlements
 add column if not exists tenant_id uuid references public.tenants(id) on delete restrict;
alter table public.payment_settlements drop constraint if exists payment_settlements_payment_method_check;
alter table public.payment_settlements add constraint payment_settlements_payment_method_check
 check(payment_method in ('bank_transfer','qris','midtrans'));
create index if not exists payment_settlements_tenant_created_idx
 on public.payment_settlements(tenant_id,created_at desc);
create unique index if not exists finance_journal_pos_settlement_source_uidx
 on public.finance_journal_entries(source_type,source_id,debit_account) where source_type='pos_midtrans_settlement';

create or replace function public.pos_reconcile_settlement_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_settlement_id uuid,p_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
 v_settlement public.payment_settlements%rowtype;
 v_item jsonb; v_sale_id uuid; v_amount bigint; v_actual bigint; v_branch_id uuid;
 v_role text; v_result jsonb; v_variance bigint;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>500 then
  raise exception using errcode='22023',message='POS_SETTLEMENT_ITEMS_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
  where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role not in ('tenant_owner','tenant_admin','finance_manager','finance_head') and not exists(
  select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner'
 ) then
  raise exception using errcode='42501',message='POS_SETTLEMENT_HQ_AUTHORITY_REQUIRED';
 end if;
 select * into v_settlement from public.payment_settlements
  where id=p_settlement_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='POS_SETTLEMENT_NOT_FOUND';
 end if;
 if v_settlement.payment_method<>'midtrans' or v_settlement.status not in ('pending','disputed') then
  raise exception using errcode='23514',message='POS_SETTLEMENT_NOT_MATCHABLE';
 end if;
 if v_settlement.net_amount_idr is null or v_settlement.net_amount_idr<>v_settlement.gross_amount_idr-v_settlement.fee_amount_idr
  or v_settlement.received_amount_idr is null then
  v_variance:=coalesce(v_settlement.received_amount_idr,0)-coalesce(v_settlement.net_amount_idr,0);
  update public.payment_settlements set status='disputed',reconciled_by=p_actor_user_id,reconciled_at=now() where id=p_settlement_id;
  return jsonb_build_object('matched',false,'varianceIdr',v_variance,'tenantId',p_tenant_id,'settlementId',p_settlement_id,'status','disputed');
 end if;
 if exists(select 1 from public.payment_settlement_items where settlement_id=p_settlement_id) then
  raise exception using errcode='23505',message='POS_SETTLEMENT_ALREADY_HAS_MATCHED_ITEMS';
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_sale_id:=nullif(v_item->>'pos_sale_id','')::uuid;
  v_amount:=nullif(v_item->>'amount_idr','')::bigint;
  if v_sale_id is null or v_amount is null or v_amount<=0 then
   raise exception using errcode='22023',message='POS_SETTLEMENT_ITEM_INVALID';
  end if;
  select s.total_idr,s.branch_id into v_actual,v_branch_id
   from public.pos_sales s join public.branches b on b.id=s.branch_id
   where s.id=v_sale_id and b.tenant_id=p_tenant_id and s.payment_status='paid';
  if not found or v_actual<>v_amount then raise exception using errcode='23514',message='POS_SETTLEMENT_SALE_AMOUNT_OR_TENANT_MISMATCH';end if;
  if not exists(select 1 from public.pos_sale_tenders t where t.sale_id=v_sale_id and t.payment_method='midtrans' and t.amount_idr=v_amount)
   or not exists(select 1 from public.pos_provider_events e where e.sale_id=v_sale_id and e.tenant_id=p_tenant_id
     and e.applied=true and e.amount_idr=v_amount and lower(e.transaction_status) in ('settlement','capture')) then
   raise exception using errcode='23514',message='POS_SETTLEMENT_SALE_HAS_NO_VERIFIED_MIDTRANS_EVENT';
  end if;
 end loop;
 v_result:=public.erp_match_payment_settlement(p_settlement_id,p_items,p_actor_user_id);
 select * into v_settlement from public.payment_settlements where id=p_settlement_id for update;
 if v_settlement.status='matched' then
  insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
  values(left('MTRX-'||v_settlement.settlement_code||'-NET',60),null,'pos_midtrans_settlement',p_settlement_id,
   v_settlement.settlement_date,'Bank Account','Midtrans Clearing',v_settlement.net_amount_idr,
   'Midtrans settlement net receipt '||v_settlement.settlement_code,'posted',p_actor_user_id)
  on conflict(entry_code) do nothing;
  if v_settlement.fee_amount_idr>0 then
   insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
   values(left('MTRX-'||v_settlement.settlement_code||'-FEE',60),null,'pos_midtrans_settlement',p_settlement_id,
    v_settlement.settlement_date,'Payment Processing Fees','Midtrans Clearing',v_settlement.fee_amount_idr,
    'Midtrans processing fee '||v_settlement.settlement_code,'posted',p_actor_user_id)
   on conflict(entry_code) do nothing;
  end if;
 end if;
 v_variance:=coalesce(v_settlement.received_amount_idr,0)-coalesce(v_settlement.net_amount_idr,0);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_midtrans_settlement_reconciled','payment_settlement',p_settlement_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'status',v_settlement.status,'gross_amount_idr',v_settlement.gross_amount_idr,
   'fee_amount_idr',v_settlement.fee_amount_idr,'net_amount_idr',v_settlement.net_amount_idr,
   'received_amount_idr',v_settlement.received_amount_idr,'variance_idr',v_variance,'match_result',v_result));
 return jsonb_build_object('matched',v_settlement.status='matched','varianceIdr',v_variance,'tenantId',p_tenant_id,
  'settlementId',p_settlement_id,'status',v_settlement.status,'grossMatchedIdr',v_settlement.gross_amount_idr);
end $$;
revoke all on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) to service_role;
