-- Finalize the cash tender row already allocated by erp_create_pos_sale_idempotent.
-- pos_create_order_with_fulfillment_atomic calls pos_record_tender_atomic afterwards
-- to materialize the immutable receipt, Finance journal and audit/idempotency records.
-- Reuse exactly one actor-bound preallocated cash tender instead of inserting a duplicate.
begin;

do $migration$
declare
  v_definition text;
  v_old text := $old$
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total+p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';end if;
 select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
 returning id into v_tender_id;
$old$;
  v_new text := $new$
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total=0 then
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
  insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
  values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
  returning id into v_tender_id;
 elsif p_payment_method='cash'
   and v_total=v_sale.total_idr
   and (select count(*) from public.pos_sale_tenders where sale_id=p_sale_id)=1
   and not exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)
 then
  select t.id into v_tender_id
  from public.pos_sale_tenders t
  where t.sale_id=p_sale_id
    and t.branch_id=p_branch_id
    and t.tender_sequence=1
    and t.payment_method='cash'
    and t.amount_idr=p_amount_idr
    and t.created_by=p_actor_user_id
    and t.reference is null
  order by t.tender_sequence
  limit 1
  for update;
  if v_tender_id is null then
   raise exception using errcode='23514',message='POS_TENDER_PREALLOCATED_MISMATCH';
  end if;
 else
  raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';
 end if;
$new$;
begin
  v_definition := pg_get_functiondef(
    'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
  );
  if position(v_old in v_definition)=0 then
    raise exception 'pos_record_tender_atomic_preallocation_anchor_missing';
  end if;
  if position('POS_TENDER_PREALLOCATED_MISMATCH' in v_definition)>0 then
    raise exception 'pos_record_tender_atomic_preallocation_patch_already_present';
  end if;
  execute replace(v_definition,v_old,v_new);
end
$migration$;

commit;
