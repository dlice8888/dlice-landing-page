do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb)'::regprocedure) into v_def;
 v_old := $old$if not found or v_sale.payment_status not in ('paid','partially_refunded') then raise exception using errcode='23514',message='POS_REFUND_SOURCE_NOT_PAID';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));$old$;
 v_new := $new$if not found or v_sale.payment_status not in ('paid','partially_refunded') then raise exception using errcode='23514',message='POS_REFUND_SOURCE_NOT_PAID';end if;
 if (select coalesce(sum(t.amount_idr),0) from public.pos_sale_tenders t where t.sale_id=p_sale_id)<>v_sale.total_idr then
  raise exception using errcode='23514',message='POS_REFUND_REQUIRES_FULL_VERIFIED_TENDER';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_TENDER_EVIDENCE_GUARD_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;