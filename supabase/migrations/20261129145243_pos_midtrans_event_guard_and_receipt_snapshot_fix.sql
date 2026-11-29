do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$old$;
 v_new := $new$if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_RECEIPT_SNAPSHOT_REFRESH_POINT_NOT_FOUND'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$if p_provider_id<>'midtrans' or p_signature_verified is distinct from true
  or p_payload_hash !~ '^[0-9a-f]{64}$' or p_event_id is null or length(p_event_id)>180
  or p_provider_order_id is null or p_provider_transaction_id is null
  or p_amount_idr is null or p_amount_idr<=0 then$old$;
 v_new := $new$if p_provider_id is distinct from 'midtrans' or p_signature_verified is distinct from true
  or p_payload_hash is null or p_payload_hash !~ '^[0-9a-f]{64}$'
  or p_event_id is null or length(btrim(p_event_id)) not between 1 and 180
  or p_timestamp is null or p_provider_order_id is null or length(btrim(p_provider_order_id))=0
  or p_provider_transaction_id is null or length(btrim(p_provider_transaction_id))=0
  or p_transaction_status is null or p_status_code is null
  or p_amount_idr is null or p_amount_idr<=0 then$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_EVENT_VALIDATION_GUARD_NOT_FOUND'; end if;
 v_def:=replace(v_def,v_old,v_new);
 execute v_def;
end $$;

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if p_payment_method<>'midtrans' or p_provider_id<>'midtrans' then$old$;
 v_new := $new$if p_payment_method is distinct from 'midtrans' or p_provider_id is distinct from 'midtrans' then$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_INTENT_PROVIDER_GUARD_NOT_FOUND'; end if;
 execute replace(v_def,v_old,v_new);
end $$;

create index if not exists pos_payment_intents_created_by_idx on public.pos_payment_intents(created_by);
create index if not exists pos_provider_events_branch_received_idx on public.pos_provider_events(branch_id,received_at desc);
