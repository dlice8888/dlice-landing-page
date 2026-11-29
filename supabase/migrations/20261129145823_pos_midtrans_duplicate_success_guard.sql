do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if v_sale.payment_status not in ('pending','paid') then raise exception using errcode='23514',message='POS_SALE_NOT_PAYABLE';end if;
  if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$old$;
 v_new := $new$if v_sale.payment_method is distinct from 'midtrans' then
   raise exception using errcode='23514',message='POS_SALE_NOT_MIDTRANS';
  end if;
  if v_sale.payment_status='paid' then
   if exists(select 1 from public.pos_sale_tenders t where t.sale_id=p_sale_id and t.payment_method='midtrans'
      and t.reference=left(p_provider_transaction_id,120)) then
    update public.pos_payment_intents set status='paid',updated_at=now() where id=v_intent.id;
    return jsonb_build_object('status','duplicate','eventId',p_event_id,'saleId',p_sale_id,'paymentStatus','paid');
   end if;
   raise exception using errcode='23514',message='POS_SALE_ALREADY_PAID_BY_DIFFERENT_TENDER';
  end if;
  if v_sale.payment_status<>'pending' then raise exception using errcode='23514',message='POS_SALE_NOT_PAYABLE';end if;
  update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_DOUBLE_TENDER_GUARD_POINT_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;
