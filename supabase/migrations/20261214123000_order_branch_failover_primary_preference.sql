-- Fail over only during initial reservation, preferring the requested branch.
-- Candidate reservations remain atomic under the existing row locks and transaction.
-- The requested branch is always attempted first; other active service-area branches are considered only after it fails eligibility/capacity.
create or replace function public.reserve_order_branch(
 p_tenant_id uuid,p_order_id uuid,p_actor_user_id uuid,p_postal_code text,p_service_date date,p_idempotency_key text,p_items jsonb
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_order public.orders%rowtype;v_area record;v_branch public.branches%rowtype;v_hours public.branch_operating_hours%rowtype;
 v_exception public.branch_operating_exceptions%rowtype;v_slot public.branch_capacity_slots%rowtype;v_item jsonb;v_product public.products%rowtype;
 v_ok boolean;v_total integer:=0;v_reservation_id uuid;v_decision public.order_branch_routing_decisions%rowtype;v_time time;v_service_at timestamptz;v_cutoff integer:=0;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_actor_user_id is null or not exists(select 1 from public.tenant_memberships m where m.tenant_id=p_tenant_id and m.user_id=p_actor_user_id and m.status='active') then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 if length(coalesce(p_postal_code,''))<4 or p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'invalid_order_route_request';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_order_id::text||':'||p_idempotency_key,0));
 select * into v_decision from public.order_branch_routing_decisions where tenant_id=p_tenant_id and order_id=p_order_id;
 if found then
  if v_decision.idempotency_key<>p_idempotency_key then raise exception 'order_already_routed_with_different_key';end if;
  return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'branchId',v_decision.branch_id,
   'reservationId',v_decision.reservation_id,'reservedCapacity',v_decision.capacity_reserved,'reason',v_decision.reason,'overCapacity',false,'replayed',true);
 end if;
 select o.* into v_order from public.orders o left join public.branches existing_branch on existing_branch.id=o.branch_id
 where o.id=p_order_id and (o.branch_id is null or existing_branch.tenant_id=p_tenant_id) for update of o;
 if not found then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 v_time:=coalesce(nullif(v_order.requested_time,'')::time,time '12:00');
 for v_area in
  select a.branch_id,a.priority from public.branch_service_areas a join public.branches b on b.id=a.branch_id
  where a.tenant_id=p_tenant_id and a.is_active=true and p_postal_code=any(a.postal_codes) and b.status='active'
   and public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,a.branch_id)
   
  order by case when v_order.branch_id is not null and a.branch_id=v_order.branch_id then 0 else 1 end, a.priority asc,a.branch_id
 loop
  select * into v_branch from public.branches where id=v_area.branch_id and tenant_id=p_tenant_id;
  v_cutoff:=0;v_hours:=null;v_exception:=null;
  v_service_at:=(p_service_date::text||' '||v_time::text)::timestamp at time zone v_branch.timezone;
  select * into v_exception from public.branch_operating_exceptions where tenant_id=p_tenant_id and branch_id=v_area.branch_id and service_date=p_service_date;
  if found and v_exception.is_closed then continue;end if;
  if found then
   if v_time<v_exception.opens_at or v_time>=v_exception.closes_at then continue;end if;
   v_cutoff:=0;
  else
   select * into v_hours from public.branch_operating_hours where tenant_id=p_tenant_id and branch_id=v_area.branch_id
    and weekday=extract(dow from p_service_date)::smallint and is_active=true;
   if not found or v_time<v_hours.opens_at or v_time>=v_hours.closes_at then continue;end if;
   v_cutoff:=v_hours.cutoff_minutes;
  end if;
  if v_service_at<now()+make_interval(mins=>coalesce(v_cutoff,0)) then continue;end if;
  insert into public.branch_capacity_slots(tenant_id,branch_id,service_date,slot_time,capacity,reserved_count)
  values(p_tenant_id,v_area.branch_id,p_service_date,v_time,coalesce(v_exception.capacity_override,v_hours.max_orders_per_slot,50),0)
  on conflict(tenant_id,branch_id,service_date,slot_time) do nothing;
  select * into v_slot from public.branch_capacity_slots where tenant_id=p_tenant_id and branch_id=v_area.branch_id
   and service_date=p_service_date and slot_time=v_time for update;
  if not found or v_slot.reserved_count>=v_slot.capacity then continue;end if;
  v_ok:=true;v_total:=0;
  for v_item in select value from jsonb_array_elements(p_items) loop
   select * into v_product from public.products where id=(v_item->>'productId')::uuid and is_active=true;
   if not found then v_ok:=false;exit;end if;
   if not exists(select 1 from public.tenant_product_catalog c where c.tenant_id=p_tenant_id
     and c.product_id=v_product.id and c.is_active and c.mapping_status='approved') then v_ok:=false;exit;end if;
   if not exists(select 1 from public.branch_product_availability a where a.tenant_id=p_tenant_id
     and a.branch_id=v_area.branch_id and a.product_id=v_product.id and a.is_available
     and (a.starts_at is null or a.starts_at<=v_service_at) and (a.ends_at is null or a.ends_at>v_service_at)) then v_ok:=false;exit;end if;
   if v_product.stock_tracking_enabled then
    perform 1 from public.branch_product_capacity where branch_id=v_area.branch_id and product_id=v_product.id
     and service_date=p_service_date and capacity-reserved_quantity>=(v_item->>'quantity')::integer for update;
    if not found then v_ok:=false;exit;end if;
   end if;
   v_total:=v_total+(v_item->>'quantity')::integer;
  end loop;
  if not v_ok then continue;end if;
  update public.branch_capacity_slots set reserved_count=reserved_count+1,updated_at=now() where id=v_slot.id;
  for v_item in select value from jsonb_array_elements(p_items) loop
   select * into v_product from public.products where id=(v_item->>'productId')::uuid;
   if v_product.stock_tracking_enabled then
    update public.branch_product_capacity set reserved_quantity=reserved_quantity+(v_item->>'quantity')::integer,updated_at=now()
     where branch_id=v_area.branch_id and product_id=v_product.id and service_date=p_service_date
      and reserved_quantity+(v_item->>'quantity')::integer<=capacity;
    if not found then raise exception 'branch_product_capacity_race';end if;
   end if;
   insert into public.order_reservations(order_id,product_id,service_date,quantity,status,expires_at,branch_id)
   values(p_order_id,v_product.id,p_service_date,(v_item->>'quantity')::integer,'active',now()+interval '30 minutes',v_area.branch_id);
  end loop;
  update public.orders set branch_id=v_area.branch_id,version=version+1,updated_at=now()
   where id=p_order_id and (branch_id is null or branch_id=v_order.branch_id);
  insert into public.order_branch_routing_decisions(tenant_id,order_id,branch_id,postal_code,reservation_id,reason,capacity_reserved,idempotency_key,service_date,slot_time,capacity_slot_id)
  values(p_tenant_id,p_order_id,v_area.branch_id,p_postal_code,null,case when v_order.branch_id is not null and v_order.branch_id<>v_area.branch_id then 'primary_branch_unavailable_failover' else 'postal_code_match_capacity_reserved' end,v_total,p_idempotency_key,p_service_date,v_time,v_slot.id)
  returning * into v_decision;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order_branch_routed','order',p_order_id::text,jsonb_build_object('tenant_id',p_tenant_id,'branch_id',v_area.branch_id,'postal_code',p_postal_code,'reserved_capacity',v_total));
  return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'branchId',v_area.branch_id,
   'reservationId',v_decision.id,'reservedCapacity',v_total,'reason',v_decision.reason,'overCapacity',false,'replayed',false);
 end loop;
 raise exception using errcode='P0001',message='NO_ELIGIBLE_BRANCH_CAPACITY';
end $$;

revoke all on function public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb) from public,anon,authenticated;
grant execute on function public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb) to service_role;
