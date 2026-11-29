-- D10-F03 tenant-scoped CRM customer segmentation snapshots.
-- All writes are atomic inside one service-role-only RPC. Marketing consent is
-- conservative: all three marketing purposes must have a latest granted event.
create table if not exists public.crm_customer_segments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid references public.branches(id) on delete restrict,
  name text not null check (length(btrim(name)) between 2 and 120),
  rules jsonb not null check (jsonb_typeof(rules)='array' and jsonb_array_length(rules) between 1 and 30),
  match_mode text not null default 'all' check (match_mode in ('all','any')),
  status text not null default 'draft' check (status in ('draft','active','archived')),
  created_by uuid not null references auth.users(id) on delete restrict,
  updated_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id,id),
  constraint crm_customer_segments_branch_tenant_fk
    foreign key (tenant_id,branch_id) references public.branches(tenant_id,id)
);
create table if not exists public.crm_customer_segment_snapshots (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  segment_id uuid not null,
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 160),
  source_revision text not null check (source_revision ~ '^[0-9a-f]{64}$'),
  evaluated_customer_count integer not null check (evaluated_customer_count >= 0),
  matched_count integer not null check (matched_count >= 0 and matched_count <= evaluated_customer_count),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (tenant_id,idempotency_key),
  unique (tenant_id,id),
  foreign key (tenant_id,segment_id) references public.crm_customer_segments(tenant_id,id) on delete restrict
);
create table if not exists public.crm_customer_segment_memberships (
  tenant_id uuid not null,
  snapshot_id uuid not null,
  segment_id uuid not null,
  customer_id uuid not null,
  metrics_snapshot jsonb not null check (jsonb_typeof(metrics_snapshot)='object'),
  created_at timestamptz not null default now(),
  primary key (tenant_id,snapshot_id,customer_id),
  foreign key (tenant_id,snapshot_id) references public.crm_customer_segment_snapshots(tenant_id,id) on delete restrict,
  foreign key (tenant_id,segment_id) references public.crm_customer_segments(tenant_id,id) on delete restrict,
  foreign key (tenant_id,customer_id) references public.crm_customers(tenant_id,id) on delete restrict
);
create index if not exists crm_customer_segments_tenant_status_idx
  on public.crm_customer_segments(tenant_id,status,branch_id);
create index if not exists crm_customer_segment_snapshots_tenant_segment_idx
  on public.crm_customer_segment_snapshots(tenant_id,segment_id,created_at desc);
create index if not exists crm_customer_segment_memberships_tenant_customer_idx
  on public.crm_customer_segment_memberships(tenant_id,customer_id,segment_id);

alter table public.crm_customer_segments enable row level security;
alter table public.crm_customer_segments force row level security;
alter table public.crm_customer_segment_snapshots enable row level security;
alter table public.crm_customer_segment_snapshots force row level security;
alter table public.crm_customer_segment_memberships enable row level security;
alter table public.crm_customer_segment_memberships force row level security;
create policy crm_customer_segments_tenant_read on public.crm_customer_segments
 for select to authenticated using (exists (
  select 1 from public.tenant_memberships tm
  where tm.tenant_id=crm_customer_segments.tenant_id and tm.user_id=(select auth.uid())
    and tm.status='active'
 ));
create policy crm_customer_segment_snapshots_tenant_read on public.crm_customer_segment_snapshots
 for select to authenticated using (exists (
  select 1 from public.tenant_memberships tm
  where tm.tenant_id=crm_customer_segment_snapshots.tenant_id and tm.user_id=(select auth.uid())
    and tm.status='active'
 ));
create policy crm_customer_segment_memberships_tenant_read on public.crm_customer_segment_memberships
 for select to authenticated using (exists (
  select 1 from public.tenant_memberships tm
  where tm.tenant_id=crm_customer_segment_memberships.tenant_id and tm.user_id=(select auth.uid())
    and tm.status='active'
 ));
revoke all on public.crm_customer_segments,public.crm_customer_segment_snapshots,public.crm_customer_segment_memberships from anon,authenticated;
grant select on public.crm_customer_segments,public.crm_customer_segment_snapshots,public.crm_customer_segment_memberships to authenticated;
grant all on public.crm_customer_segments,public.crm_customer_segment_snapshots,public.crm_customer_segment_memberships to service_role;

create or replace function public.crm_refresh_customer_segment_atomic(
 p_tenant_id uuid,p_segment_id uuid,p_actor_user_id uuid,p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path=''
as $function$
declare
 v_segment public.crm_customer_segments%rowtype;
 v_existing public.crm_customer_segment_snapshots%rowtype;
 v_snapshot public.crm_customer_segment_snapshots%rowtype;
 v_customer record;
 v_metrics jsonb;
 v_rule jsonb;
 v_field text;
 v_op text;
 v_actual text;
 v_value jsonb;
 v_low text;
 v_high text;
 v_rule_match boolean;
 v_customer_match boolean;
 v_any_match boolean;
 v_all_match boolean;
 v_rule_count integer;
 v_evaluated integer:=0;
 v_matched integer:=0;
 v_rows jsonb:='[]'::jsonb;
 v_source_revision text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='CRM_SEGMENT_SERVICE_ROLE_REQUIRED';
 end if;
 if p_tenant_id is null or p_segment_id is null or p_actor_user_id is null
   or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 160 then
  raise exception using errcode='22023',message='CRM_SEGMENT_REFRESH_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id
    and tm.status='active' and tm.role in ('tenant_owner','tenant_admin'))
  and not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id
   where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active
    and au.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  raise exception using errcode='42501',message='CRM_SEGMENT_ACTOR_NOT_AUTHORIZED';
 end if;
 select * into v_segment from public.crm_customer_segments
  where tenant_id=p_tenant_id and id=p_segment_id and status='active' for update;
 if not found then raise exception using errcode='P0002',message='CRM_SEGMENT_NOT_ACTIVE';
 end if;
 select * into v_existing from public.crm_customer_segment_snapshots
  where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
 if found then
  if v_existing.segment_id<>p_segment_id then
   raise exception using errcode='23505',message='CRM_SEGMENT_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('status','duplicate','snapshot_id',v_existing.id,
   'tenant_id',p_tenant_id,'segment_id',p_segment_id,
   'evaluated_customer_count',v_existing.evaluated_customer_count,
   'matched_count',v_existing.matched_count,'source_revision',v_existing.source_revision);
 end if;
 v_rule_count:=jsonb_array_length(v_segment.rules);
 if v_rule_count<1 or v_rule_count>30 then
  raise exception using errcode='22023',message='CRM_SEGMENT_RULE_COUNT_INVALID';
 end if;
 for v_rule in select value from jsonb_array_elements(v_segment.rules) loop
  v_field:=v_rule->>'field'; v_op:=v_rule->>'op'; v_value:=v_rule->'value';
  if v_field not in ('lifetime_value_idr','reconciled_order_count','net_loyalty_points',
      'days_since_last_paid','first_paid_at','last_paid_at','marketing_consent','branch_id','customer_status')
    or v_op not in ('eq','ne','gt','gte','lt','lte','between','in','is_null') then
   raise exception using errcode='22023',message='CRM_SEGMENT_RULE_UNSUPPORTED';
  end if;
  if v_field in ('marketing_consent','branch_id','customer_status') and v_op in ('gt','gte','lt','lte','between') then
   raise exception using errcode='22023',message='CRM_SEGMENT_OPERATOR_FIELD_MISMATCH';
  end if;
  if v_field in ('first_paid_at','last_paid_at','marketing_consent','branch_id','customer_status')
    and v_op in ('gt','gte','lt','lte') and v_field<>'first_paid_at' and v_field<>'last_paid_at' then
   raise exception using errcode='22023',message='CRM_SEGMENT_OPERATOR_FIELD_MISMATCH';
  end if;
 end loop;

 for v_customer in
  select c.id,c.tenant_id,c.branch_id,c.status,c.marketing_status
  from public.crm_customers c
  where c.tenant_id=p_tenant_id and c.status='active'
    and (v_segment.branch_id is null or c.branch_id=v_segment.branch_id)
  order by c.id
 loop
  v_evaluated:=v_evaluated+1;
  with customer_closes as (
   select f.* from public.crm_transaction_links l
   join public.crm_financial_close_projections f
    on f.tenant_id=l.tenant_id and f.source_type=l.source_type and f.source_id=l.source_id
   where l.tenant_id=p_tenant_id and l.customer_id=v_customer.id and f.status='reconciled'
  ), consent_latest as (
   select distinct on (purpose) purpose,decision
   from public.crm_customer_consent_events
   where tenant_id=p_tenant_id and customer_id=v_customer.id
    and purpose in ('marketing_email','marketing_sms','marketing_whatsapp')
   order by purpose,occurred_at desc,id desc
  )
  select jsonb_build_object(
   'lifetime_value_idr',coalesce((select sum(greatest(subtotal_idr-discount_idr-processed_refunds_idr,0)) from customer_closes),0),
   'reconciled_order_count',(select count(*) from customer_closes),
   'net_loyalty_points',coalesce((select sum(points) from public.crm_loyalty_ledger where tenant_id=p_tenant_id and customer_id=v_customer.id),0),
   'first_paid_at',(select min(reconciled_at) from customer_closes),
   'last_paid_at',(select max(reconciled_at) from customer_closes),
   'days_since_last_paid',case when (select max(reconciled_at) from customer_closes) is null then null
    else greatest(current_date-(select max(reconciled_at)::date from customer_closes),0) end,
   'marketing_consent',case when exists(select 1 from consent_latest where decision='withdrawn') then 'withdrawn'
    when (select count(*) from consent_latest)=3 and (select bool_and(decision='granted') from consent_latest) then 'granted'
    else 'unknown' end,
   'branch_id',v_customer.branch_id,'customer_status',v_customer.status
  ) into v_metrics;
  v_customer_match:=true; v_any_match:=false; v_all_match:=true;
  for v_rule in select value from jsonb_array_elements(v_segment.rules) loop
   v_field:=v_rule->>'field'; v_op:=v_rule->>'op'; v_value:=v_rule->'value';
   v_actual:=v_metrics->>v_field;
   if v_op='is_null' then
    v_rule_match:=((v_actual is null)=((v_value='true'::jsonb)));
   elsif v_actual is null then
    v_rule_match:=false;
   elsif v_op='in' then
    v_rule_match:=exists(select 1 from jsonb_array_elements_text(v_value) x where x=v_actual);
   elsif v_op='between' then
    v_low:=v_value->>0; v_high:=v_value->>1;
    if v_field in ('lifetime_value_idr','reconciled_order_count','net_loyalty_points','days_since_last_paid') then
     v_rule_match:=v_actual::numeric between v_low::numeric and v_high::numeric;
    elsif v_field in ('first_paid_at','last_paid_at') then
     v_rule_match:=v_actual::timestamptz between v_low::timestamptz and v_high::timestamptz;
    else raise exception using errcode='22023',message='CRM_SEGMENT_BETWEEN_FIELD_UNSUPPORTED'; end if;
   elsif v_field in ('lifetime_value_idr','reconciled_order_count','net_loyalty_points','days_since_last_paid') then
    v_rule_match:=case v_op when 'eq' then v_actual::numeric=(v_value#>>'{}')::numeric
     when 'ne' then v_actual::numeric<>(v_value#>>'{}')::numeric
     when 'gt' then v_actual::numeric>(v_value#>>'{}')::numeric
     when 'gte' then v_actual::numeric>=(v_value#>>'{}')::numeric
     when 'lt' then v_actual::numeric<(v_value#>>'{}')::numeric
     when 'lte' then v_actual::numeric<=(v_value#>>'{}')::numeric else false end;
   elsif v_field in ('first_paid_at','last_paid_at') then
    v_rule_match:=case v_op when 'eq' then v_actual::timestamptz=(v_value#>>'{}')::timestamptz
     when 'ne' then v_actual::timestamptz<>(v_value#>>'{}')::timestamptz
     when 'gt' then v_actual::timestamptz>(v_value#>>'{}')::timestamptz
     when 'gte' then v_actual::timestamptz>=(v_value#>>'{}')::timestamptz
     when 'lt' then v_actual::timestamptz<(v_value#>>'{}')::timestamptz
     when 'lte' then v_actual::timestamptz<=(v_value#>>'{}')::timestamptz else false end;
   else
    v_rule_match:=case v_op when 'eq' then v_actual=(v_value#>>'{}')
     when 'ne' then v_actual<>(v_value#>>'{}') else false end;
   end if;
   v_any_match:=v_any_match or v_rule_match;
   v_all_match:=v_all_match and v_rule_match;
  end loop;
  v_customer_match:=case v_segment.match_mode when 'all' then v_all_match else v_any_match end;
  if v_customer_match then
   v_matched:=v_matched+1;
   v_rows:=v_rows||jsonb_build_array(jsonb_build_object('customer_id',v_customer.id,'metrics',v_metrics));
  end if;
 end loop;
 select encode(pg_catalog.sha256(convert_to(coalesce(jsonb_agg(jsonb_build_object(
   'customer_id',c.id,'revision',f.source_snapshot_sha256,'reconciled_at',f.reconciled_at)
   order by c.id,f.id)::text,'[]'),'UTF8')),'hex')
 into v_source_revision
 from public.crm_customers c
 left join public.crm_transaction_links l on l.tenant_id=c.tenant_id and l.customer_id=c.id
 left join public.crm_financial_close_projections f on f.tenant_id=l.tenant_id
  and f.source_type=l.source_type and f.source_id=l.source_id and f.status='reconciled'
 where c.tenant_id=p_tenant_id and c.status='active'
  and (v_segment.branch_id is null or c.branch_id=v_segment.branch_id);
 insert into public.crm_customer_segment_snapshots(tenant_id,segment_id,idempotency_key,
  source_revision,evaluated_customer_count,matched_count,created_by)
 values(p_tenant_id,p_segment_id,p_idempotency_key,v_source_revision,v_evaluated,v_matched,p_actor_user_id)
 returning * into v_snapshot;
 insert into public.crm_customer_segment_memberships(tenant_id,snapshot_id,segment_id,customer_id,metrics_snapshot)
 select p_tenant_id,v_snapshot.id,p_segment_id,(x->>'customer_id')::uuid,x->'metrics'
 from jsonb_array_elements(v_rows) x;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'crm.customer_segment.refreshed','crm_customer_segment_snapshots',v_snapshot.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'segment_id',p_segment_id,'evaluated_customer_count',v_evaluated,
   'matched_count',v_matched,'source_revision',v_source_revision));
 return jsonb_build_object('status','refreshed','snapshot_id',v_snapshot.id,'tenant_id',p_tenant_id,
  'segment_id',p_segment_id,'evaluated_customer_count',v_evaluated,'matched_count',v_matched,
  'source_revision',v_source_revision);
end;
$function$;
revoke all on function public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text) to service_role;
