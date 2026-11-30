-- KDS ticket items carry explicit tenant and branch scope for POS and Order dispatch.
CREATE OR REPLACE FUNCTION public.dlice_dispatch_kitchen_ticket()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare ticket_id uuid; v_tenant_id uuid;
begin
  if tg_table_name = 'pos_sales' then
    if new.payment_status <> 'paid' then return new; end if;
    select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
    if v_tenant_id is null then raise exception using errcode='23503',message='KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED'; end if;
    insert into public.kitchen_tickets(branch_id,pos_sale_id)
    values(new.branch_id,new.id)
    on conflict do nothing
    returning id into ticket_id;
    if ticket_id is not null then
      insert into public.kitchen_ticket_items(tenant_id,branch_id,kitchen_ticket_id,pos_sale_item_id,product_id,product_name_snapshot,quantity,modifier_snapshot,substitution_snapshot)
      select v_tenant_id,new.branch_id,ticket_id,i.id,i.product_id,i.product_name_snapshot,i.quantity,i.modifier_snapshot,i.substitution_snapshot
      from public.pos_sale_items i where i.sale_id=new.id;
    end if;
    return new;
  end if;

  if new.payment_status = 'paid'
     and (new.operational_status in ('confirmed','preparing')
       or new.fulfillment_status in ('accepted','preparing')) then
    select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
    if v_tenant_id is null then raise exception using errcode='23503',message='KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED'; end if;
    insert into public.kitchen_tickets(branch_id,order_id)
    values(new.branch_id,new.id)
    on conflict do nothing
    returning id into ticket_id;
    if ticket_id is not null then
      insert into public.kitchen_ticket_items(tenant_id,branch_id,kitchen_ticket_id,order_item_id,product_id,product_name_snapshot,quantity,modifier_snapshot,substitution_snapshot)
      select v_tenant_id,new.branch_id,ticket_id,i.id,i.product_id,i.product_name_snapshot,i.quantity,i.modifier_snapshot,i.substitution_snapshot
      from public.order_items i where i.order_id=new.id;
    end if;
  end if;
  return new;
end;
$function$
;