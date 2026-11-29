drop trigger if exists pos_refund_items_immutable on public.pos_refund_items;
create trigger pos_refund_items_immutable before update or delete on public.pos_refund_items
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();
drop trigger if exists pos_refund_process_requests_immutable on public.pos_refund_process_requests;
create trigger pos_refund_process_requests_immutable before update or delete on public.pos_refund_process_requests
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();
drop trigger if exists pos_sale_void_requests_immutable on public.pos_sale_void_requests;
create trigger pos_sale_void_requests_immutable before update or delete on public.pos_sale_void_requests
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb)'::regprocedure) into v_def;
 v_old := $old$declare v_sale public.pos_sales%rowtype; v_refund public.refund_records%rowtype;
 v_item jsonb; v_sale_item_id uuid; v_qty integer; v_line_amount bigint; v_sum bigint:=0;
 v_sold_qty integer; v_refunded_qty integer; v_fp text; v_approval_id uuid; v_existing public.refund_records%rowtype;$old$;
 v_new := $new$declare v_sale public.pos_sales%rowtype; v_refund public.refund_records%rowtype;
 v_item jsonb; v_sale_item_id uuid; v_qty integer; v_line_amount bigint; v_sum bigint:=0;
 v_sold_qty integer; v_line_total bigint; v_refunded_qty integer; v_fp text; v_approval_id uuid; v_existing public.refund_records%rowtype;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_DECLARATION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$select quantity into v_sold_qty from public.pos_sale_items where id=v_sale_item_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='23503',message='POS_REFUND_ITEM_SALE_MISMATCH';end if;$old$;
 v_new := $new$select quantity,line_total_idr into v_sold_qty,v_line_total from public.pos_sale_items where id=v_sale_item_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='23503',message='POS_REFUND_ITEM_SALE_MISMATCH';end if;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_ITEM_VALUE_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$if v_qty>v_sold_qty-v_refunded_qty then raise exception using errcode='23514',message='POS_REFUND_ITEM_QUANTITY_EXCEEDED';end if;
  v_sum:=v_sum+v_line_amount;$old$;
 v_new := $new$if v_qty>v_sold_qty-v_refunded_qty then raise exception using errcode='23514',message='POS_REFUND_ITEM_QUANTITY_EXCEEDED';end if;
  if v_line_amount>floor(v_line_total::numeric*v_qty/v_sold_qty)::bigint then raise exception using errcode='23514',message='POS_REFUND_ITEM_AMOUNT_EXCEEDED';end if;
  v_sum:=v_sum+v_line_amount;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_ITEM_AMOUNT_GUARD_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_process_refund_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure) into v_def;
 v_old := $old$declare v_refund public.refund_records%rowtype; v_sale public.pos_sales%rowtype;
 v_existing public.pos_refund_process_requests%rowtype; v_fp text; v_refunded bigint; v_response jsonb;
 v_credit_account text;$old$;
 v_new := $new$declare v_refund public.refund_records%rowtype; v_sale public.pos_sales%rowtype;
 v_existing public.pos_refund_process_requests%rowtype; v_fp text; v_refunded bigint; v_response jsonb;
 v_credit_account text; v_role text;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_PROCESS_DECLARATION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 v_fp:=$old$;
 v_new := $new$if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 v_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,array['tenant_owner','tenant_admin','finance_manager','finance_head']);
 if v_role is null then raise exception using errcode='42501',message='POS_REFUND_PROCESSOR_ROLE_REQUIRED';end if;
 v_fp:=$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_PROCESS_ROLE_PATCH_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;
