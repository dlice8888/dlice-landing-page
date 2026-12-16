-- Forward-only Order Management queue cursor contract.
-- Adds a deterministic (created_at, source_id) keyset cursor without breaking
-- callers still using the original seven-argument RPC.
create or replace function public.list_unified_order_queue(
 p_tenant_id uuid,
 p_actor_user_id uuid,
 p_branch_ids uuid[],
 p_channels text[],
 p_cursor_created_at timestamptz,
 p_cursor_source_id uuid,
 p_limit integer,
 p_statuses text[]
) returns jsonb
language plpgsql
security invoker
set search_path=''
as $$
declare
 v_allowed uuid[];
 v_requested uuid[];
 v_rows jsonb;
 v_next_created_at timestamptz;
 v_next_source_id uuid;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';
 end if;
 if p_limit is null or p_limit<1 or p_limit>200 then
  raise exception using errcode='22023',message='ORDER_QUEUE_LIMIT_INVALID';
 end if;
 if (p_cursor_created_at is null)<>(p_cursor_source_id is null) then
  raise exception using errcode='22023',message='ORDER_QUEUE_CURSOR_INVALID';
 end if;
 if not exists(
  select 1 from public.tenant_memberships
  where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active'
 ) then
  raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';
 end if;
 if p_channels is not null and not(p_channels <@ array['online','pos']::text[]) then
  raise exception using errcode='22023',message='ORDER_QUEUE_CHANNEL_INVALID';
 end if;
 select coalesce(array_agg(b.id),'{}'::uuid[]) into v_allowed
 from public.branches b
 where b.tenant_id=p_tenant_id
  and public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,b.id);
 v_requested:=case when coalesce(cardinality(p_branch_ids),0)=0 then v_allowed else p_branch_ids end;
 if not(v_requested <@ v_allowed) then
  raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';
 end if;
 with page as (
  select q.*
  from public.unified_order_queue_source q
  where q.tenant_id=p_tenant_id
   and q.branch_id=any(v_requested)
   and (p_channels is null or q.channel=any(p_channels))
   and (p_statuses is null or q.payment_status=any(p_statuses)
        or q.operational_status=any(p_statuses)
        or q.fulfillment_status=any(p_statuses))
   and (
    p_cursor_created_at is null
    or q.created_at<p_cursor_created_at
    or (q.created_at=p_cursor_created_at and q.source_id<p_cursor_source_id)
   )
  order by q.created_at desc,q.source_id desc
  limit p_limit
 )
 select coalesce(jsonb_agg(to_jsonb(page) order by page.created_at desc,page.source_id desc),'[]'::jsonb),
        (array_agg(page.created_at order by page.created_at desc,page.source_id desc))[cardinality(array_agg(page.created_at))],
        (array_agg(page.source_id order by page.created_at desc,page.source_id desc))[cardinality(array_agg(page.source_id))]
 into v_rows,v_next_created_at,v_next_source_id
 from page;
 return jsonb_build_object(
  'scope',jsonb_build_object('tenantId',p_tenant_id,'branchIds',v_requested),
  'rows',v_rows,
  'nextCursor',case when v_next_created_at is null then null else
   jsonb_build_object('createdAt',v_next_created_at,'sourceId',v_next_source_id) end
 );
end
$$;
revoke all on function public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,uuid,integer,text[]) from public,anon,authenticated;
grant execute on function public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,uuid,integer,text[]) to service_role;
