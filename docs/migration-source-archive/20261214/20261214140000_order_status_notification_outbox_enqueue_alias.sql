-- Status changes and their customer notification outbox event commit atomically.
create or replace function public.append_order_timeline_event(
 p_tenant_id uuid,p_branch_id uuid,p_order_id uuid,p_source text,p_source_event_id text,p_actor_user_id uuid,
 p_status_type text,p_old_status text,p_new_status text,p_reason text,p_expected_version integer,p_idempotency_key text,
 p_payment_evidence_type text default null,p_handover_acknowledgement text default null
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
 v_order public.orders%rowtype;
 v_event public.order_timeline_events%rowtype;
 v_new_version integer;
 v_domain text;
 v_transition jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_status_type not in ('payment','operational','fulfillment','reservation') then raise exception 'invalid_timeline_type';end if;
 if p_actor_user_id is null or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';
 end if;
 if p_idempotency_key is null or length(trim(p_idempotency_key))<8 or length(p_idempotency_key)>120 then
  raise exception using errcode='22023',message='ORDER_TIMELINE_INPUT_INVALID';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_order_id::text||':'||p_idempotency_key,0));
 select * into v_order from public.orders where id=p_order_id and branch_id=p_branch_id for update;
 if not found then raise exception 'order_not_found';end if;
 select * into v_event from public.order_timeline_events
 where tenant_id=p_tenant_id and order_id=p_order_id and idempotency_key=p_idempotency_key;
 if found then
  if v_event.branch_id<>p_branch_id or v_event.source<>p_source or v_event.source_event_id<>p_source_event_id then
   raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
   'sourceEventId',p_source_event_id,'version',v_event.version,'duplicate',true);
 end if;
 select * into v_event from public.order_timeline_events
 where tenant_id=p_tenant_id and source=p_source and source_event_id=p_source_event_id;
 if found then
  if v_event.order_id<>p_order_id or v_event.branch_id<>p_branch_id or v_event.idempotency_key<>p_idempotency_key then
   raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
   'sourceEventId',p_source_event_id,'version',v_event.version,'duplicate',true);
 end if;
 if v_order.version<>p_expected_version then raise exception using errcode='40001',message='ORDER_TIMELINE_STALE_VERSION';end if;

 if p_status_type='reservation' then
  update public.orders set version=version+1,updated_at=now() where id=p_order_id and version=p_expected_version;
 else
  v_domain:=case p_status_type when 'operational' then 'order' else p_status_type end;
  v_transition:=public.pos_transition_order_state_atomic(
   p_tenant_id,p_branch_id,p_actor_user_id,p_order_id,v_domain,p_new_status,v_order.state_version,
   encode(extensions.digest('order-timeline:'||p_idempotency_key,'sha256'),'hex'),
   p_payment_evidence_type,p_handover_acknowledgement,p_reason
  );
  update public.orders set version=version+1,updated_at=now() where id=p_order_id and version=p_expected_version;
 end if;
 if not found then raise exception using errcode='40001',message='ORDER_TIMELINE_STALE_VERSION';end if;
 v_new_version:=p_expected_version+1;

 insert into public.order_timeline_events(tenant_id,branch_id,order_id,source,source_event_id,idempotency_key,actor_user_id,status_type,old_status,new_status,reason,version)
 values(p_tenant_id,p_branch_id,p_order_id,p_source,p_source_event_id,p_idempotency_key,p_actor_user_id,p_status_type,p_old_status,p_new_status,left(p_reason,500),v_new_version)
 on conflict do nothing returning * into v_event;
 if not found then
  select * into v_event from public.order_timeline_events
  where tenant_id=p_tenant_id and ((order_id=p_order_id and idempotency_key=p_idempotency_key) or (source=p_source and source_event_id=p_source_event_id))
  limit 1;
  if not found then raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_CONFLICT';end if;
  if v_event.order_id<>p_order_id or v_event.branch_id<>p_branch_id or v_event.idempotency_key<>p_idempotency_key
   or v_event.source<>p_source or v_event.source_event_id<>p_source_event_id then
   raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
   'sourceEventId',p_source_event_id,'version',v_event.version,'duplicate',true);
 end if;
 if p_status_type='reservation' then
  insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
  values(p_order_id,'reservation',p_old_status,p_new_status,p_actor_user_id,left(p_reason,500));
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order_timeline_event_appended','order',p_order_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'source',p_source,'source_event_id',p_source_event_id,'status_type',p_status_type,'new_status',p_new_status));
 end if;

 -- Every customer-visible payment/order/fulfillment transition atomically enqueues
 -- one consent-aware notification. The worker rechecks consent immediately before send.
 if p_status_type in ('payment','operational','fulfillment')
   and v_order.customer_whatsapp is not null
   and v_order.tracking_token_hash is not null then
  insert into public.order_notification_outbox(
   tenant_id,branch_id,order_id,customer_token_hash,channel,recipient,message,idempotency_key
  ) values(
   p_tenant_id,p_branch_id,p_order_id,v_order.tracking_token_hash,'whatsapp',v_order.customer_whatsapp,
   left('Pembaruan pesanan: '||p_status_type||' → '||p_new_status||'.',500),
   'order-status:'||v_event.id::text
  ) on conflict(tenant_id,idempotency_key) do nothing;
 end if;

 return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
  'sourceEventId',p_source_event_id,'version',v_new_version,'duplicate',false);
end $$;
revoke all on function public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text) to service_role;
