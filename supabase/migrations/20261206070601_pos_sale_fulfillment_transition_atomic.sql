-- Add a versioned, idempotent POS fulfillment state machine.
-- Order status and fulfillment status remain distinct but advance atomically.
begin;

create table if not exists public.pos_sale_fulfillment_transition_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 fulfillment_id uuid not null references public.pos_sale_fulfillments(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 idempotency_key text not null check(length(idempotency_key) between 8 and 120),
 payload_fingerprint text not null check(payload_fingerprint ~ '^[a-f0-9]{64}$'),
 response jsonb not null,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,actor_user_id,idempotency_key)
);

create index if not exists pos_sale_fulfillment_transition_requests_sale_idx
 on public.pos_sale_fulfillment_transition_requests(tenant_id,branch_id,sale_id,created_at desc);

alter table public.pos_sale_fulfillment_transition_requests enable row level security;
drop policy if exists pos_sale_fulfillment_transition_requests_service_only
 on public.pos_sale_fulfillment_transition_requests;
create policy pos_sale_fulfillment_transition_requests_service_only
 on public.pos_sale_fulfillment_transition_requests for all to anon,authenticated
 using(false) with check(false);
revoke all on public.pos_sale_fulfillment_transition_requests from public,anon,authenticated;
grant select,insert on public.pos_sale_fulfillment_transition_requests to service_role;

create or replace function public.pos_transition_sale_fulfillment_atomic(
 p_tenant_id uuid,
 p_branch_id uuid,
 p_sale_id uuid,
 p_actor_user_id uuid,
 p_expected_version integer,
 p_next_fulfillment_status text,
 p_idempotency_key text,
 p_reason text
) returns jsonb
language plpgsql
security invoker
set search_path=''
as $function$
declare
 v_row public.pos_sale_fulfillments%rowtype;
 v_prior public.pos_sale_fulfillment_transition_requests%rowtype;
 v_fingerprint text;
 v_next_order_status text;
 v_next_version integer;
 v_response jsonb;
 v_allowed boolean:=false;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_FULFILLMENT_SERVICE_ROLE_REQUIRED';
 end if;
 if p_tenant_id is null or p_branch_id is null or p_sale_id is null or p_actor_user_id is null
  or p_expected_version is null or p_expected_version<1
  or p_next_fulfillment_status not in ('accepted','preparing','ready','dispatched','fulfilled','failed','cancelled')
  or p_idempotency_key is null or length(p_idempotency_key) not between 8 and 120
  or length(btrim(coalesce(p_reason,''))) not between 3 and 500 then
  raise exception using errcode='22023',message='POS_FULFILLMENT_TRANSITION_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='POS_FULFILLMENT_BRANCH_SCOPE_DENIED';
 end if;

 v_fingerprint:=encode(extensions.digest(jsonb_build_object(
  'tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'expected_version',p_expected_version,'next_status',p_next_fulfillment_status,
  'reason',btrim(p_reason)
 )::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(
  p_tenant_id::text||':'||p_actor_user_id::text||':'||p_idempotency_key,0));

 select * into v_prior from public.pos_sale_fulfillment_transition_requests
 where tenant_id=p_tenant_id and actor_user_id=p_actor_user_id and idempotency_key=p_idempotency_key
 for update;
 if found then
  if v_prior.payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='POS_FULFILLMENT_IDEMPOTENCY_COLLISION';
  end if;
  return v_prior.response||jsonb_build_object('idempotent_replay',true);
 end if;

 select * into v_row from public.pos_sale_fulfillments
 where tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id
 for update;
 if not found then raise exception using errcode='P0002',message='POS_FULFILLMENT_NOT_FOUND'; end if;
 if v_row.version<>p_expected_version then
  raise exception using errcode='40001',message='POS_FULFILLMENT_VERSION_CONFLICT';
 end if;

 v_allowed:=case p_next_fulfillment_status
  when 'accepted' then v_row.fulfillment_status='queued'
  when 'preparing' then v_row.fulfillment_status='accepted'
  when 'ready' then v_row.fulfillment_status='preparing'
  when 'dispatched' then v_row.fulfillment_status='ready' and v_row.order_type='delivery'
  when 'fulfilled' then (v_row.fulfillment_status='ready' and v_row.order_type<>'delivery')
    or (v_row.fulfillment_status='dispatched' and v_row.order_type='delivery')
  when 'failed' then v_row.fulfillment_status in ('accepted','preparing','ready','dispatched')
  when 'cancelled' then v_row.fulfillment_status in ('queued','accepted','preparing','ready')
  else false
 end;
 if not v_allowed then
  raise exception using errcode='23514',message='POS_FULFILLMENT_TRANSITION_NOT_ALLOWED';
 end if;

 v_next_order_status:=case p_next_fulfillment_status
  when 'accepted' then 'confirmed'
  when 'preparing' then 'preparing'
  when 'ready' then case when v_row.order_type='delivery' then 'waiting_for_courier' else 'ready_for_pickup' end
  when 'dispatched' then 'in_delivery'
  when 'fulfilled' then 'completed'
  when 'failed' then 'delivery_issue'
  when 'cancelled' then 'cancelled'
 end;
 v_next_version:=v_row.version+1;

 update public.pos_sale_fulfillments
 set fulfillment_status=p_next_fulfillment_status,
  order_status=v_next_order_status,
  version=v_next_version,
  updated_at=now()
 where id=v_row.id;

 insert into public.pos_sale_fulfillment_events(
  tenant_id,branch_id,sale_id,fulfillment_id,actor_user_id,domain,
  previous_status,next_status,version,event_type,metadata
 ) values
 (p_tenant_id,p_branch_id,p_sale_id,v_row.id,p_actor_user_id,'fulfillment',
  v_row.fulfillment_status,p_next_fulfillment_status,v_next_version,'status_transition',
  jsonb_build_object('idempotency_key',p_idempotency_key,'reason',btrim(p_reason),'order_type',v_row.order_type)),
 (p_tenant_id,p_branch_id,p_sale_id,v_row.id,p_actor_user_id,'order',
  v_row.order_status,v_next_order_status,v_next_version,'status_transition',
  jsonb_build_object('idempotency_key',p_idempotency_key,'reason',btrim(p_reason),'fulfillment_status',p_next_fulfillment_status));

 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_sale_fulfillment_transitioned','pos_sale_fulfillment',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
   'previous_fulfillment_status',v_row.fulfillment_status,'next_fulfillment_status',p_next_fulfillment_status,
   'previous_order_status',v_row.order_status,'next_order_status',v_next_order_status,
   'version',v_next_version,'idempotency_key',p_idempotency_key,'reason',btrim(p_reason)));

 v_response:=jsonb_build_object('ok',true,'replayed',false,'sale_id',p_sale_id,
  'fulfillment_id',v_row.id,'order_status',v_next_order_status,
  'fulfillment_status',p_next_fulfillment_status,'version',v_next_version);

 insert into public.pos_sale_fulfillment_transition_requests(
  tenant_id,branch_id,sale_id,fulfillment_id,actor_user_id,idempotency_key,payload_fingerprint,response
 ) values(p_tenant_id,p_branch_id,p_sale_id,v_row.id,p_actor_user_id,p_idempotency_key,v_fingerprint,v_response);

 return v_response;
end;
$function$;

revoke all on function public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)
 from public,anon,authenticated;
grant execute on function public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)
 to service_role;

commit;
