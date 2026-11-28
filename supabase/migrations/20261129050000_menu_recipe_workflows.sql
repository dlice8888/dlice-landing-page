-- Official Menu/Recipe tenant workflow migration; depends on tenant foundation.
-- D05-F01/F02/F03/F04/F06/F09/F10: tenant catalog, branch availability, pricing, BOM and recipe rollout.
-- Product master is currently global; tenant_product_catalog is required before tenant-specific rollout.
begin;

-- The legacy product master is global. Tenant membership is established only by an explicit
-- tenant-owner-approved mapping; transaction history is never used as an implicit catalog claim.
create table if not exists public.tenant_product_catalog (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,
 catalog_version integer not null default 1 check(catalog_version>0),
 is_active boolean not null default false,
 mapping_status text not null default 'pending_approval' check(mapping_status in ('pending_approval','approved','rejected')),
 mapping_source text not null check(mapping_source in ('owner_approved_explicit','existing_branch_product_capacity')),
 mapping_evidence_reference text not null check(length(btrim(mapping_evidence_reference)) between 1 and 240),
 mapped_by uuid references auth.users(id) on delete restrict,
 mapped_at timestamptz not null default now(),
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 published_by uuid references auth.users(id) on delete restrict,
 published_at timestamptz,
 primary key(tenant_id,product_id),
 unique(tenant_id,product_id,catalog_version)
);
create table if not exists public.tenant_product_catalog_mapping_events (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 product_id uuid not null,
 catalog_version integer not null check(catalog_version>0),
 event_type text not null check(event_type in ('source_discovered','mapped','approved','republished')),
 mapping_source text not null check(mapping_source in ('owner_approved_explicit','existing_branch_product_capacity')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 1 and 240),
 actor_user_id uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create index if not exists tenant_product_catalog_mapping_events_history_idx
 on public.tenant_product_catalog_mapping_events(tenant_id,product_id,created_at desc);

-- Safe source discovery only: a branch capacity row proves a branch/tenant association,
-- but it does not grant catalog publication. Keep the discovered mapping pending owner approval.
with discovered as (
 insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,
  mapping_source,mapping_evidence_reference)
 select distinct b.tenant_id,c.product_id,1,false,'pending_approval','existing_branch_product_capacity',
  'branch_product_capacity:'||c.branch_id::text||':'||c.service_date::text
 from public.branch_product_capacity c
 join public.branches b on b.id=c.branch_id
 on conflict(tenant_id,product_id) do nothing
 returning tenant_id,product_id,catalog_version,mapping_source,mapping_evidence_reference
)
insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
 mapping_source,evidence_reference,actor_user_id)
select tenant_id,product_id,catalog_version,'source_discovered',mapping_source,mapping_evidence_reference,null
from discovered;

create table if not exists public.tenant_product_categories (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 category_code text not null,name text not null,parent_id uuid,
 sort_order integer not null default 0,is_active boolean not null default true,
 unique(tenant_id,category_code),unique(tenant_id,id),
 foreign key(tenant_id,parent_id) references public.tenant_product_categories(tenant_id,id) on delete restrict
);
create table if not exists public.tenant_product_modifier_options (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,modifier_group text not null,modifier_code text not null,
 name text not null,price_delta_idr bigint not null default 0 check(price_delta_idr>=0),is_required boolean not null default false,
 is_active boolean not null default true,unique(tenant_id,product_id,modifier_group,modifier_code),
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create table if not exists public.branch_product_availability (
 tenant_id uuid not null references public.tenants(id) on delete restrict,branch_id uuid not null,product_id uuid not null,
 is_available boolean not null default true,starts_at timestamptz,ends_at timestamptz,reason text not null,
 version integer not null default 1 check(version>0),updated_by uuid not null references auth.users(id) on delete restrict,
 updated_at timestamptz not null default now(),primary key(tenant_id,branch_id,product_id),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 check(ends_at is null or starts_at is null or ends_at>starts_at)
);
create table if not exists public.tenant_regions (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 region_code text not null,name text not null,is_active boolean not null default true,unique(tenant_id,region_code)
);
alter table public.branches add column if not exists region_id uuid;
create unique index if not exists tenant_regions_tenant_id_id_uidx on public.tenant_regions(tenant_id,id);
do $region_fk$ begin
 if not exists(select 1 from pg_constraint where conname='branches_tenant_region_scope_fk' and conrelid='public.branches'::regclass) then
  alter table public.branches add constraint branches_tenant_region_scope_fk
   foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict;
 end if;
end $region_fk$;
create table if not exists public.pricing_policies (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 scope text not null check(scope in ('central','regional','branch')),branch_id uuid,region_id uuid,
 product_id uuid not null references public.products(id) on delete restrict,price_idr bigint not null check(price_idr>=0),
 effective_from timestamptz not null,effective_to timestamptz,approval_id uuid,
 version integer not null default 1 check(version>0),created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),check(effective_to is null or effective_to>effective_from),
 check((scope='central' and branch_id is null and region_id is null) or
  (scope='regional' and branch_id is null and region_id is not null) or
  (scope='branch' and branch_id is not null and region_id is null)),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create index if not exists pricing_policy_resolution_idx on public.pricing_policies(tenant_id,product_id,effective_from desc);
-- Legacy recipes/products are global. Tenant ownership is established through the tenant catalog association,
-- while this composite FK proves the scoped recipe belongs to exactly that catalog product.
create unique index if not exists recipes_id_product_id_scope_uidx on public.recipes(id,product_id);
create table if not exists public.tenant_recipe_scopes (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 recipe_id uuid not null,product_id uuid not null,
 is_active boolean not null default true,
 approved_by uuid not null references auth.users(id) on delete restrict,
 approved_at timestamptz not null default now(),
 primary key(tenant_id,recipe_id),
 foreign key(recipe_id,product_id) references public.recipes(id,product_id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
-- Legacy inventory_items are global; tenant ownership is derived only from existing branch stock
-- relations or an explicit owner-approved mapping. Branch balances remain branch-scoped.
create table if not exists public.tenant_inventory_catalog (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
 is_active boolean not null default true,
 mapping_source text not null check(mapping_source in ('existing_branch_inventory','owner_approved_explicit')),
 mapping_evidence_reference text not null check(length(btrim(mapping_evidence_reference)) between 1 and 240),
 mapped_by uuid references auth.users(id) on delete restrict,
 mapped_at timestamptz not null default now(),
 primary key(tenant_id,inventory_item_id)
);
create table if not exists public.tenant_inventory_catalog_mapping_events (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 inventory_item_id uuid not null,
 event_type text not null check(event_type in ('source_discovered','mapped','disabled','enabled')),
 mapping_source text not null check(mapping_source in ('existing_branch_inventory','owner_approved_explicit')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 1 and 240),
 actor_user_id uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict
);
create index if not exists tenant_inventory_catalog_mapping_events_history_idx
 on public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,created_at desc);

-- Existing branch_inventory rows are an authoritative branch-to-tenant inventory relationship.
-- Backfill only those observed relations; never assign all global inventory items to every tenant.
with discovered as (
 insert into public.tenant_inventory_catalog(tenant_id,inventory_item_id,is_active,mapping_source,mapping_evidence_reference)
 select distinct b.tenant_id,bi.inventory_item_id,true,'existing_branch_inventory','branch_inventory:'||bi.branch_id::text
 from public.branch_inventory bi join public.branches b on b.id=bi.branch_id
 on conflict(tenant_id,inventory_item_id) do nothing
 returning tenant_id,inventory_item_id,mapping_source,mapping_evidence_reference
)
insert into public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,event_type,mapping_source,evidence_reference,actor_user_id)
select tenant_id,inventory_item_id,'source_discovered',mapping_source,mapping_evidence_reference,null
from discovered;

create table if not exists public.recipe_bom_versions (
 tenant_id uuid not null,
 recipe_id uuid not null,
 version integer not null check(version>0),
 status text not null default 'draft' check(status in ('draft','active','retired')),
 effective_from date,
 effective_to date,
 payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 created_by uuid not null references auth.users(id) on delete restrict,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 primary key(tenant_id,recipe_id,version),
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 check(effective_to is null or effective_from is null or effective_to>=effective_from),
 check((status='active' and approved_by is not null and approved_at is not null and effective_from is not null)
    or status<>'active')
);
create unique index if not exists recipe_bom_one_active_version_uidx
 on public.recipe_bom_versions(tenant_id,recipe_id) where status='active';
create table if not exists public.recipe_bom_lines (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 recipe_id uuid not null,
 version integer not null,
 inventory_item_id uuid,
 child_recipe_id uuid,
 quantity numeric(14,4) not null check(quantity>0),
 unit text not null check(length(btrim(unit)) between 1 and 32),
 position integer not null default 0,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,recipe_id,version) references public.recipe_bom_versions(tenant_id,recipe_id,version) on delete restrict,
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
 foreign key(tenant_id,child_recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 check(num_nonnulls(inventory_item_id,child_recipe_id)=1),
 check(child_recipe_id is null or child_recipe_id<>recipe_id)
);
create unique index if not exists recipe_bom_inventory_component_uidx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id) where inventory_item_id is not null;
create unique index if not exists recipe_bom_child_recipe_component_uidx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,child_recipe_id) where child_recipe_id is not null;
create index if not exists recipe_bom_lines_version_position_idx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,position,id);

create table if not exists public.recipe_change_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,recipe_id uuid not null,
 created_by uuid not null references auth.users(id) on delete restrict,change_set jsonb not null check(jsonb_typeof(change_set)='object'),
 costing_snapshot jsonb,status text not null default 'draft' check(status in ('draft','pending_approval','approved','rejected','rolling_out','completed','failed')),
 version integer not null default 1,idempotency_key text not null,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 unique(tenant_id,idempotency_key),unique(tenant_id,id)
);
alter table public.recipe_change_requests add column if not exists reason text;
alter table public.recipe_change_requests add column if not exists effective_from date;
alter table public.recipe_change_requests add column if not exists proposed_bom_version integer;
alter table public.recipe_change_requests add column if not exists approved_by uuid references auth.users(id) on delete restrict;
alter table public.recipe_change_requests add column if not exists approved_at timestamptz;
alter table public.recipe_change_requests add column if not exists decision_reason text;
create table if not exists public.recipe_change_rollout_branches (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 request_id uuid not null,branch_id uuid not null,
 status text not null default 'pending' check(status in ('pending','published','acknowledged','failed')),
 error text,updated_at timestamptz not null default now(),foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,request_id) references public.recipe_change_requests(tenant_id,id) on delete cascade,
 unique(request_id,branch_id)
);



create table if not exists public.pricing_change_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 scope text not null check(scope in ('central','regional','branch')),branch_id uuid,region_id uuid,product_id uuid not null,
 price_idr bigint not null check(price_idr>=0),effective_from date not null,
 reason text not null check(length(btrim(reason)) between 8 and 1000),
 status text not null default 'pending_approval' check(status in ('pending_approval','approved','rejected','cancelled')),
 idempotency_key text not null,payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}
 p_tenant_id uuid,p_actor_user_id uuid,p_version integer,p_products jsonb,p_categories jsonb,p_branch_ids uuid[]
) returns jsonb language plpgsql security invoker set search_path=''
as $catalog$
declare
 v_item jsonb;v_category jsonb;v_product_id uuid;v_product public.products%rowtype;
 v_product_ids uuid[]:='{}'::uuid[];v_skus text[]:='{}'::text[];
 v_branch_ids uuid[]:='{}'::uuid[];v_branch_id uuid;v_category_code text;v_category_name text;
 v_evidence text;v_mapped_count integer:=0;v_was_mapped boolean;v_prior_status text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';
 end if;
 if p_version is null or p_version<1 or coalesce(jsonb_typeof(p_products),'')<>'array'
  or jsonb_array_length(p_products)<1 or jsonb_array_length(p_products)>500
  or coalesce(jsonb_typeof(p_categories),'array')<>'array'
  or coalesce(cardinality(p_branch_ids),0)>500 then
  raise exception using errcode='22023',message='CATALOG_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id
  and tm.tenant_id=p_tenant_id and tm.status='active'
  and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true) then
  raise exception using errcode='42501',message='CATALOG_TENANT_OWNER_REQUIRED';
 end if;
 for v_category in select value from jsonb_array_elements(coalesce(p_categories,'[]'::jsonb)) loop
  v_category_code:=nullif(left(btrim(coalesce(v_category->>'code','')),80),'');
  v_category_name:=nullif(left(btrim(coalesce(v_category->>'name','')),120),'');
  if v_category_code is null or v_category_name is null then
   raise exception using errcode='22023',message='CATALOG_CATEGORY_INVALID';
  end if;
  insert into public.tenant_product_categories(tenant_id,category_code,name,parent_id,sort_order,is_active)
  values(p_tenant_id,v_category_code,v_category_name,nullif(v_category->>'parentId','')::uuid,
   coalesce((v_category->>'sortOrder')::integer,0),true)
  on conflict(tenant_id,category_code) do update set name=excluded.name,parent_id=excluded.parent_id,
   sort_order=excluded.sort_order,is_active=true;
 end loop;
 foreach v_branch_id in array coalesce(p_branch_ids,'{}'::uuid[]) loop
  if v_branch_id=any(v_branch_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_BRANCH';end if;
  if not exists(select 1 from public.branches b where b.id=v_branch_id and b.tenant_id=p_tenant_id) then
   raise exception using errcode='42501',message='CATALOG_BRANCH_SCOPE_DENIED';
  end if;
  v_branch_ids:=array_append(v_branch_ids,v_branch_id);
 end loop;
 for v_item in select value from jsonb_array_elements(p_products) loop
  v_product_id:=nullif(v_item->>'productId','')::uuid;
  v_evidence:=nullif(left(btrim(coalesce(v_item#>>'{mappingEvidence,reference}','')),240),'');
  if v_product_id is null or v_evidence is null
   or coalesce(v_item#>>'{mappingEvidence,source}','')<>'owner_approved_explicit' then
   raise exception using errcode='22023',message='CATALOG_MAPPING_EVIDENCE_REQUIRED';
  end if;
  if v_product_id=any(v_product_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_PRODUCT';end if;
  select * into v_product from public.products where id=v_product_id for share;
  if not found or v_product.slug<>v_item->>'sku' or v_product.name<>v_item->>'name' then
   raise exception using errcode='23503',message='CATALOG_GLOBAL_PRODUCT_MISMATCH';
  end if;
  if v_product.slug=any(v_skus) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_SKU';end if;
  select tpc.mapping_status into v_prior_status from public.tenant_product_catalog tpc
   where tpc.tenant_id=p_tenant_id and tpc.product_id=v_product_id for update;
  v_was_mapped:=found;
  insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
   mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at)
  values(p_tenant_id,v_product_id,p_version,true,'approved','owner_approved_explicit',v_evidence,p_actor_user_id,p_actor_user_id,now(),p_actor_user_id,now())
  on conflict(tenant_id,product_id) do update set catalog_version=excluded.catalog_version,is_active=true,
   mapping_status='approved',mapping_source=excluded.mapping_source,mapping_evidence_reference=excluded.mapping_evidence_reference,
   mapped_by=coalesce(public.tenant_product_catalog.mapped_by,excluded.mapped_by),mapped_at=coalesce(public.tenant_product_catalog.mapped_at,now()),
   approved_by=excluded.mapped_by,approved_at=now(),published_by=excluded.published_by,published_at=now();
  insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
   mapping_source,evidence_reference,actor_user_id)
  values(p_tenant_id,v_product_id,p_version,
   case when not v_was_mapped then 'mapped' when v_prior_status='pending_approval' then 'approved' else 'republished' end,
   'owner_approved_explicit',v_evidence,p_actor_user_id);
  v_product_ids:=array_append(v_product_ids,v_product_id);v_skus:=array_append(v_skus,v_product.slug);
  v_mapped_count:=v_mapped_count+1;
 end loop;
 foreach v_branch_id in array v_branch_ids loop
  foreach v_product_id in array v_product_ids loop
   insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,reason,version,updated_by)
   values(p_tenant_id,v_branch_id,v_product_id,true,'catalog_published',1,p_actor_user_id)
   on conflict(tenant_id,branch_id,product_id) do nothing;
  end loop;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_product_catalog_published','tenant_product_catalog',p_tenant_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'catalog_version',p_version,'product_ids',to_jsonb(v_product_ids),
   'branch_ids',to_jsonb(v_branch_ids),'mapping_count',v_mapped_count));
 return jsonb_build_object('tenantId',p_tenant_id,'catalogVersion',p_version,
  'mappedProductIds',to_jsonb(v_product_ids),'publishedBranches',to_jsonb(v_branch_ids),
  'exceptions','[]'::jsonb,'mappingSource','owner_approved_explicit');
end $catalog$;
revoke all on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) from public,anon,authenticated;
grant execute on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) to service_role;

do $policy$ declare t text; begin
 foreach t in array array['tenant_product_catalog','tenant_product_catalog_mapping_events','tenant_product_categories','tenant_product_modifier_options','branch_product_availability',
  'tenant_regions','pricing_policies','tenant_recipe_scopes','tenant_inventory_catalog','tenant_inventory_catalog_mapping_events',
  'recipe_bom_versions','recipe_bom_lines','recipe_change_requests','recipe_change_rollout_branches'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.tenant_product_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_product_catalog_mapping_events to service_role;
 revoke update,delete on public.tenant_inventory_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_inventory_catalog_mapping_events to service_role;
 revoke update,delete on public.recipe_bom_lines from service_role;
 grant select,insert on public.recipe_bom_lines to service_role;
end $policy$;

create or replace function public.save_recipe_bom(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_lines jsonb,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $save_bom$
declare
 v_latest integer;v_existing public.recipe_bom_versions%rowtype;v_line jsonb;
 v_inventory_item_id uuid;v_child_recipe_id uuid;v_quantity numeric;v_unit text;v_position integer;
 v_payload_sha256 text;v_line_count integer:=0;v_cycle boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='RECIPE_BOM_SERVICE_ROLE_REQUIRED';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='RECIPE_BOM_BRANCH_SCOPE_DENIED';
 end if;
 if p_version is null or p_version<1 or p_expected_version is null or p_expected_version<0
  or p_version<>p_expected_version+1 or coalesce(jsonb_typeof(p_lines),'')<>'array'
  or jsonb_array_length(p_lines)<1 or jsonb_array_length(p_lines)>200 then
  raise exception using errcode='22023',message='RECIPE_BOM_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_recipe_scopes s
  join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_BOM_TENANT_RECIPE_SCOPE_DENIED';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-bom',0));
 v_payload_sha256:=encode(extensions.digest(p_lines::text,'sha256'),'hex');
 select * into v_existing from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if found then
  if v_existing.payload_sha256<>v_payload_sha256 then
   raise exception using errcode='23505',message='RECIPE_BOM_VERSION_PAYLOAD_MISMATCH';
  end if;
  select count(*)::integer into v_line_count from public.recipe_bom_lines
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
  return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status',v_existing.status,
   'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',true);
 end if;
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 if v_latest<>p_expected_version then
  raise exception using errcode='40001',message='RECIPE_BOM_STALE_VERSION';
 end if;
 insert into public.recipe_bom_versions(tenant_id,recipe_id,version,status,payload_sha256,created_by)
 values(p_tenant_id,p_recipe_id,p_version,'draft',v_payload_sha256,p_actor_user_id);
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_inventory_item_id:=nullif(v_line->>'inventoryItemId','')::uuid;
  v_child_recipe_id:=nullif(v_line->>'childRecipeId','')::uuid;
  v_quantity:=nullif(v_line->>'quantity','')::numeric;
  v_unit:=nullif(left(btrim(coalesce(v_line->>'unit','')),32),'');
  v_position:=coalesce(nullif(v_line->>'position','')::integer,0);
  if num_nonnulls(v_inventory_item_id,v_child_recipe_id)<>1 or v_quantity is null or v_quantity<=0
   or v_unit is null or v_position<0 then
   raise exception using errcode='22023',message='RECIPE_BOM_LINE_INVALID';
  end if;
  if v_inventory_item_id is not null and not exists(select 1 from public.tenant_inventory_catalog ic
   where ic.tenant_id=p_tenant_id and ic.inventory_item_id=v_inventory_item_id and ic.is_active) then
   raise exception using errcode='42501',message='RECIPE_BOM_INVENTORY_SCOPE_DENIED';
  end if;
  if v_child_recipe_id is not null then
   if not exists(select 1 from public.tenant_recipe_scopes s where s.tenant_id=p_tenant_id
    and s.recipe_id=v_child_recipe_id and s.is_active) then
    raise exception using errcode='42501',message='RECIPE_BOM_CHILD_RECIPE_SCOPE_DENIED';
   end if;
   if not exists(select 1 from public.recipe_bom_versions v where v.tenant_id=p_tenant_id
    and v.recipe_id=v_child_recipe_id and v.status='active') then
    raise exception using errcode='23503',message='RECIPE_BOM_CHILD_RECIPE_NOT_ACTIVE';
   end if;
   with recursive recipe_tree(recipe_id) as (
    select v_child_recipe_id
    union
    select l.child_recipe_id
    from recipe_tree t
    join public.recipe_bom_versions v on v.tenant_id=p_tenant_id and v.recipe_id=t.recipe_id and v.status='active'
    join public.recipe_bom_lines l on l.tenant_id=v.tenant_id and l.recipe_id=v.recipe_id and l.version=v.version
    where l.child_recipe_id is not null
   )
   select exists(select 1 from recipe_tree where recipe_id=p_recipe_id) into v_cycle;
   if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
  end if;
  insert into public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id,child_recipe_id,quantity,unit,position)
  values(p_tenant_id,p_recipe_id,p_version,v_inventory_item_id,v_child_recipe_id,v_quantity,v_unit,v_position);
  v_line_count:=v_line_count+1;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe_bom_draft_saved','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,
   'expected_version',p_expected_version,'line_count',v_line_count,'payload_sha256',v_payload_sha256));
 return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status','draft',
  'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',false);
end;
$save_bom$;
revoke all on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) from public,anon,authenticated;
grant execute on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) to service_role;

drop function if exists public.resolve_effective_product_price(uuid,uuid,uuid,timestamptz);
create or replace function public.resolve_effective_product_price(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_business_at timestamptz
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_branch public.branches%rowtype;v_price public.pricing_policies%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='PRICING_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id;
 if not found or not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_PRODUCT_SCOPE_DENIED';end if;
 select * into v_price from public.pricing_policies p where p.tenant_id=p_tenant_id and p.product_id=p_product_id
  and p.effective_from<=p_business_at and (p.effective_to is null or p.effective_to>p_business_at)
  and (p.scope='branch' and p.branch_id=p_branch_id or p.scope='regional' and p.region_id=v_branch.region_id or p.scope='central')
 order by case p.scope when 'branch' then 1 when 'regional' then 2 else 3 end,p.effective_from desc limit 1;
 if not found then raise exception 'effective_price_not_found';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'productId',p_product_id,'priceIdr',v_price.price_idr,
  'scope',v_price.scope,'policyVersion',v_price.version,'effectiveFrom',v_price.effective_from);
end $$;
revoke all on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) to service_role;

create or replace function public.set_branch_product_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_available boolean,p_starts_at timestamptz,p_ends_at timestamptz,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_version integer;v_row public.branch_product_availability%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='BRANCH_PRODUCT_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active) then raise exception using errcode='42501',message='TENANT_PRODUCT_SCOPE_DENIED';end if;
 select version into v_version from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id for update;
 if not found then v_version:=0;end if;
 if v_version<>p_expected_version then raise exception using errcode='40001',message='BRANCH_AVAILABILITY_STALE_VERSION';end if;
 insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,starts_at,ends_at,reason,version,updated_by)
 values(p_tenant_id,p_branch_id,p_product_id,p_available,p_starts_at,p_ends_at,left(p_reason,500),v_version+1,p_actor_user_id)
 on conflict(tenant_id,branch_id,product_id) do update set is_available=excluded.is_available,starts_at=excluded.starts_at,
  ends_at=excluded.ends_at,reason=excluded.reason,version=excluded.version,updated_by=excluded.updated_by,updated_at=now()
 returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'branch_product_availability_changed','product',p_product_id::text,jsonb_build_object('branch_id',p_branch_id,'available',p_available,'version',v_row.version,'reason',p_reason));
 return jsonb_build_object('productId',v_row.product_id,'branchId',v_row.branch_id,'available',v_row.is_available,'version',v_row.version);
end $$;
revoke all on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) from public,anon,authenticated;
grant execute on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) to service_role;

rollback;),
 requested_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 check((scope='central' and branch_id is null and region_id is null) or
 (scope='regional' and branch_id is null and region_id is not null) or
 (scope='branch' and branch_id is not null and region_id is null)),
 unique(tenant_id,idempotency_key),unique(tenant_id,id)
);
create table if not exists public.menu_stock_availability_quotes (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null,branch_id uuid not null,
 idempotency_key text not null,payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}
 p_tenant_id uuid,p_actor_user_id uuid,p_version integer,p_products jsonb,p_categories jsonb,p_branch_ids uuid[]
) returns jsonb language plpgsql security invoker set search_path=''
as $catalog$
declare
 v_item jsonb;v_category jsonb;v_product_id uuid;v_product public.products%rowtype;
 v_product_ids uuid[]:='{}'::uuid[];v_skus text[]:='{}'::text[];
 v_branch_ids uuid[]:='{}'::uuid[];v_branch_id uuid;v_category_code text;v_category_name text;
 v_evidence text;v_mapped_count integer:=0;v_was_mapped boolean;v_prior_status text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';
 end if;
 if p_version is null or p_version<1 or coalesce(jsonb_typeof(p_products),'')<>'array'
  or jsonb_array_length(p_products)<1 or jsonb_array_length(p_products)>500
  or coalesce(jsonb_typeof(p_categories),'array')<>'array'
  or coalesce(cardinality(p_branch_ids),0)>500 then
  raise exception using errcode='22023',message='CATALOG_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id
  and tm.tenant_id=p_tenant_id and tm.status='active'
  and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true) then
  raise exception using errcode='42501',message='CATALOG_TENANT_OWNER_REQUIRED';
 end if;
 for v_category in select value from jsonb_array_elements(coalesce(p_categories,'[]'::jsonb)) loop
  v_category_code:=nullif(left(btrim(coalesce(v_category->>'code','')),80),'');
  v_category_name:=nullif(left(btrim(coalesce(v_category->>'name','')),120),'');
  if v_category_code is null or v_category_name is null then
   raise exception using errcode='22023',message='CATALOG_CATEGORY_INVALID';
  end if;
  insert into public.tenant_product_categories(tenant_id,category_code,name,parent_id,sort_order,is_active)
  values(p_tenant_id,v_category_code,v_category_name,nullif(v_category->>'parentId','')::uuid,
   coalesce((v_category->>'sortOrder')::integer,0),true)
  on conflict(tenant_id,category_code) do update set name=excluded.name,parent_id=excluded.parent_id,
   sort_order=excluded.sort_order,is_active=true;
 end loop;
 foreach v_branch_id in array coalesce(p_branch_ids,'{}'::uuid[]) loop
  if v_branch_id=any(v_branch_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_BRANCH';end if;
  if not exists(select 1 from public.branches b where b.id=v_branch_id and b.tenant_id=p_tenant_id) then
   raise exception using errcode='42501',message='CATALOG_BRANCH_SCOPE_DENIED';
  end if;
  v_branch_ids:=array_append(v_branch_ids,v_branch_id);
 end loop;
 for v_item in select value from jsonb_array_elements(p_products) loop
  v_product_id:=nullif(v_item->>'productId','')::uuid;
  v_evidence:=nullif(left(btrim(coalesce(v_item#>>'{mappingEvidence,reference}','')),240),'');
  if v_product_id is null or v_evidence is null
   or coalesce(v_item#>>'{mappingEvidence,source}','')<>'owner_approved_explicit' then
   raise exception using errcode='22023',message='CATALOG_MAPPING_EVIDENCE_REQUIRED';
  end if;
  if v_product_id=any(v_product_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_PRODUCT';end if;
  select * into v_product from public.products where id=v_product_id for share;
  if not found or v_product.slug<>v_item->>'sku' or v_product.name<>v_item->>'name' then
   raise exception using errcode='23503',message='CATALOG_GLOBAL_PRODUCT_MISMATCH';
  end if;
  if v_product.slug=any(v_skus) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_SKU';end if;
  select tpc.mapping_status into v_prior_status from public.tenant_product_catalog tpc
   where tpc.tenant_id=p_tenant_id and tpc.product_id=v_product_id for update;
  v_was_mapped:=found;
  insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
   mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at)
  values(p_tenant_id,v_product_id,p_version,true,'approved','owner_approved_explicit',v_evidence,p_actor_user_id,p_actor_user_id,now(),p_actor_user_id,now())
  on conflict(tenant_id,product_id) do update set catalog_version=excluded.catalog_version,is_active=true,
   mapping_status='approved',mapping_source=excluded.mapping_source,mapping_evidence_reference=excluded.mapping_evidence_reference,
   mapped_by=coalesce(public.tenant_product_catalog.mapped_by,excluded.mapped_by),mapped_at=coalesce(public.tenant_product_catalog.mapped_at,now()),
   approved_by=excluded.mapped_by,approved_at=now(),published_by=excluded.published_by,published_at=now();
  insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
   mapping_source,evidence_reference,actor_user_id)
  values(p_tenant_id,v_product_id,p_version,
   case when not v_was_mapped then 'mapped' when v_prior_status='pending_approval' then 'approved' else 'republished' end,
   'owner_approved_explicit',v_evidence,p_actor_user_id);
  v_product_ids:=array_append(v_product_ids,v_product_id);v_skus:=array_append(v_skus,v_product.slug);
  v_mapped_count:=v_mapped_count+1;
 end loop;
 foreach v_branch_id in array v_branch_ids loop
  foreach v_product_id in array v_product_ids loop
   insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,reason,version,updated_by)
   values(p_tenant_id,v_branch_id,v_product_id,true,'catalog_published',1,p_actor_user_id)
   on conflict(tenant_id,branch_id,product_id) do nothing;
  end loop;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_product_catalog_published','tenant_product_catalog',p_tenant_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'catalog_version',p_version,'product_ids',to_jsonb(v_product_ids),
   'branch_ids',to_jsonb(v_branch_ids),'mapping_count',v_mapped_count));
 return jsonb_build_object('tenantId',p_tenant_id,'catalogVersion',p_version,
  'mappedProductIds',to_jsonb(v_product_ids),'publishedBranches',to_jsonb(v_branch_ids),
  'exceptions','[]'::jsonb,'mappingSource','owner_approved_explicit');
end $catalog$;
revoke all on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) from public,anon,authenticated;
grant execute on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) to service_role;

do $policy$ declare t text; begin
 foreach t in array array['tenant_product_catalog','tenant_product_catalog_mapping_events','tenant_product_categories','tenant_product_modifier_options','branch_product_availability',
  'tenant_regions','pricing_policies','tenant_recipe_scopes','tenant_inventory_catalog','tenant_inventory_catalog_mapping_events',
  'recipe_bom_versions','recipe_bom_lines','recipe_change_requests','recipe_change_rollout_branches'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.tenant_product_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_product_catalog_mapping_events to service_role;
 revoke update,delete on public.tenant_inventory_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_inventory_catalog_mapping_events to service_role;
 revoke update,delete on public.recipe_bom_lines from service_role;
 grant select,insert on public.recipe_bom_lines to service_role;
end $policy$;

create or replace function public.save_recipe_bom(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_lines jsonb,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $save_bom$
declare
 v_latest integer;v_existing public.recipe_bom_versions%rowtype;v_line jsonb;
 v_inventory_item_id uuid;v_child_recipe_id uuid;v_quantity numeric;v_unit text;v_position integer;
 v_payload_sha256 text;v_line_count integer:=0;v_cycle boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='RECIPE_BOM_SERVICE_ROLE_REQUIRED';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='RECIPE_BOM_BRANCH_SCOPE_DENIED';
 end if;
 if p_version is null or p_version<1 or p_expected_version is null or p_expected_version<0
  or p_version<>p_expected_version+1 or coalesce(jsonb_typeof(p_lines),'')<>'array'
  or jsonb_array_length(p_lines)<1 or jsonb_array_length(p_lines)>200 then
  raise exception using errcode='22023',message='RECIPE_BOM_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_recipe_scopes s
  join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_BOM_TENANT_RECIPE_SCOPE_DENIED';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-bom',0));
 v_payload_sha256:=encode(extensions.digest(p_lines::text,'sha256'),'hex');
 select * into v_existing from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if found then
  if v_existing.payload_sha256<>v_payload_sha256 then
   raise exception using errcode='23505',message='RECIPE_BOM_VERSION_PAYLOAD_MISMATCH';
  end if;
  select count(*)::integer into v_line_count from public.recipe_bom_lines
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
  return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status',v_existing.status,
   'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',true);
 end if;
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 if v_latest<>p_expected_version then
  raise exception using errcode='40001',message='RECIPE_BOM_STALE_VERSION';
 end if;
 insert into public.recipe_bom_versions(tenant_id,recipe_id,version,status,payload_sha256,created_by)
 values(p_tenant_id,p_recipe_id,p_version,'draft',v_payload_sha256,p_actor_user_id);
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_inventory_item_id:=nullif(v_line->>'inventoryItemId','')::uuid;
  v_child_recipe_id:=nullif(v_line->>'childRecipeId','')::uuid;
  v_quantity:=nullif(v_line->>'quantity','')::numeric;
  v_unit:=nullif(left(btrim(coalesce(v_line->>'unit','')),32),'');
  v_position:=coalesce(nullif(v_line->>'position','')::integer,0);
  if num_nonnulls(v_inventory_item_id,v_child_recipe_id)<>1 or v_quantity is null or v_quantity<=0
   or v_unit is null or v_position<0 then
   raise exception using errcode='22023',message='RECIPE_BOM_LINE_INVALID';
  end if;
  if v_inventory_item_id is not null and not exists(select 1 from public.tenant_inventory_catalog ic
   where ic.tenant_id=p_tenant_id and ic.inventory_item_id=v_inventory_item_id and ic.is_active) then
   raise exception using errcode='42501',message='RECIPE_BOM_INVENTORY_SCOPE_DENIED';
  end if;
  if v_child_recipe_id is not null then
   if not exists(select 1 from public.tenant_recipe_scopes s where s.tenant_id=p_tenant_id
    and s.recipe_id=v_child_recipe_id and s.is_active) then
    raise exception using errcode='42501',message='RECIPE_BOM_CHILD_RECIPE_SCOPE_DENIED';
   end if;
   if not exists(select 1 from public.recipe_bom_versions v where v.tenant_id=p_tenant_id
    and v.recipe_id=v_child_recipe_id and v.status='active') then
    raise exception using errcode='23503',message='RECIPE_BOM_CHILD_RECIPE_NOT_ACTIVE';
   end if;
   with recursive recipe_tree(recipe_id) as (
    select v_child_recipe_id
    union
    select l.child_recipe_id
    from recipe_tree t
    join public.recipe_bom_versions v on v.tenant_id=p_tenant_id and v.recipe_id=t.recipe_id and v.status='active'
    join public.recipe_bom_lines l on l.tenant_id=v.tenant_id and l.recipe_id=v.recipe_id and l.version=v.version
    where l.child_recipe_id is not null
   )
   select exists(select 1 from recipe_tree where recipe_id=p_recipe_id) into v_cycle;
   if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
  end if;
  insert into public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id,child_recipe_id,quantity,unit,position)
  values(p_tenant_id,p_recipe_id,p_version,v_inventory_item_id,v_child_recipe_id,v_quantity,v_unit,v_position);
  v_line_count:=v_line_count+1;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe_bom_draft_saved','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,
   'expected_version',p_expected_version,'line_count',v_line_count,'payload_sha256',v_payload_sha256));
 return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status','draft',
  'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',false);
end;
$save_bom$;
revoke all on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) from public,anon,authenticated;
grant execute on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) to service_role;

drop function if exists public.resolve_effective_product_price(uuid,uuid,uuid,timestamptz);
create or replace function public.resolve_effective_product_price(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_business_at timestamptz
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_branch public.branches%rowtype;v_price public.pricing_policies%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='PRICING_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id;
 if not found or not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_PRODUCT_SCOPE_DENIED';end if;
 select * into v_price from public.pricing_policies p where p.tenant_id=p_tenant_id and p.product_id=p_product_id
  and p.effective_from<=p_business_at and (p.effective_to is null or p.effective_to>p_business_at)
  and (p.scope='branch' and p.branch_id=p_branch_id or p.scope='regional' and p.region_id=v_branch.region_id or p.scope='central')
 order by case p.scope when 'branch' then 1 when 'regional' then 2 else 3 end,p.effective_from desc limit 1;
 if not found then raise exception 'effective_price_not_found';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'productId',p_product_id,'priceIdr',v_price.price_idr,
  'scope',v_price.scope,'policyVersion',v_price.version,'effectiveFrom',v_price.effective_from);
end $$;
revoke all on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) to service_role;

create or replace function public.set_branch_product_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_available boolean,p_starts_at timestamptz,p_ends_at timestamptz,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_version integer;v_row public.branch_product_availability%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='BRANCH_PRODUCT_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active) then raise exception using errcode='42501',message='TENANT_PRODUCT_SCOPE_DENIED';end if;
 select version into v_version from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id for update;
 if not found then v_version:=0;end if;
 if v_version<>p_expected_version then raise exception using errcode='40001',message='BRANCH_AVAILABILITY_STALE_VERSION';end if;
 insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,starts_at,ends_at,reason,version,updated_by)
 values(p_tenant_id,p_branch_id,p_product_id,p_available,p_starts_at,p_ends_at,left(p_reason,500),v_version+1,p_actor_user_id)
 on conflict(tenant_id,branch_id,product_id) do update set is_available=excluded.is_available,starts_at=excluded.starts_at,
  ends_at=excluded.ends_at,reason=excluded.reason,version=excluded.version,updated_by=excluded.updated_by,updated_at=now()
 returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'branch_product_availability_changed','product',p_product_id::text,jsonb_build_object('branch_id',p_branch_id,'available',p_available,'version',v_row.version,'reason',p_reason));
 return jsonb_build_object('productId',v_row.product_id,'branchId',v_row.branch_id,'available',v_row.is_available,'version',v_row.version);
end $$;
revoke all on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) from public,anon,authenticated;
grant execute on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) to service_role;

rollback;),
 result jsonb not null,created_by uuid not null references auth.users(id) on delete restrict,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,idempotency_key)
);
do $extra_rls$ declare t text; begin
 foreach t in array array['pricing_change_requests','menu_stock_availability_quotes'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.menu_stock_availability_quotes from service_role;
 grant select,insert on public.menu_stock_availability_quotes to service_role;
end $extra_rls$;

create or replace function public.publish_product_catalog(
 p_tenant_id uuid,p_actor_user_id uuid,p_version integer,p_products jsonb,p_categories jsonb,p_branch_ids uuid[]
) returns jsonb language plpgsql security invoker set search_path=''
as $catalog$
declare
 v_item jsonb;v_category jsonb;v_product_id uuid;v_product public.products%rowtype;
 v_product_ids uuid[]:='{}'::uuid[];v_skus text[]:='{}'::text[];
 v_branch_ids uuid[]:='{}'::uuid[];v_branch_id uuid;v_category_code text;v_category_name text;
 v_evidence text;v_mapped_count integer:=0;v_was_mapped boolean;v_prior_status text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';
 end if;
 if p_version is null or p_version<1 or coalesce(jsonb_typeof(p_products),'')<>'array'
  or jsonb_array_length(p_products)<1 or jsonb_array_length(p_products)>500
  or coalesce(jsonb_typeof(p_categories),'array')<>'array'
  or coalesce(cardinality(p_branch_ids),0)>500 then
  raise exception using errcode='22023',message='CATALOG_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id
  and tm.tenant_id=p_tenant_id and tm.status='active'
  and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true) then
  raise exception using errcode='42501',message='CATALOG_TENANT_OWNER_REQUIRED';
 end if;
 for v_category in select value from jsonb_array_elements(coalesce(p_categories,'[]'::jsonb)) loop
  v_category_code:=nullif(left(btrim(coalesce(v_category->>'code','')),80),'');
  v_category_name:=nullif(left(btrim(coalesce(v_category->>'name','')),120),'');
  if v_category_code is null or v_category_name is null then
   raise exception using errcode='22023',message='CATALOG_CATEGORY_INVALID';
  end if;
  insert into public.tenant_product_categories(tenant_id,category_code,name,parent_id,sort_order,is_active)
  values(p_tenant_id,v_category_code,v_category_name,nullif(v_category->>'parentId','')::uuid,
   coalesce((v_category->>'sortOrder')::integer,0),true)
  on conflict(tenant_id,category_code) do update set name=excluded.name,parent_id=excluded.parent_id,
   sort_order=excluded.sort_order,is_active=true;
 end loop;
 foreach v_branch_id in array coalesce(p_branch_ids,'{}'::uuid[]) loop
  if v_branch_id=any(v_branch_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_BRANCH';end if;
  if not exists(select 1 from public.branches b where b.id=v_branch_id and b.tenant_id=p_tenant_id) then
   raise exception using errcode='42501',message='CATALOG_BRANCH_SCOPE_DENIED';
  end if;
  v_branch_ids:=array_append(v_branch_ids,v_branch_id);
 end loop;
 for v_item in select value from jsonb_array_elements(p_products) loop
  v_product_id:=nullif(v_item->>'productId','')::uuid;
  v_evidence:=nullif(left(btrim(coalesce(v_item#>>'{mappingEvidence,reference}','')),240),'');
  if v_product_id is null or v_evidence is null
   or coalesce(v_item#>>'{mappingEvidence,source}','')<>'owner_approved_explicit' then
   raise exception using errcode='22023',message='CATALOG_MAPPING_EVIDENCE_REQUIRED';
  end if;
  if v_product_id=any(v_product_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_PRODUCT';end if;
  select * into v_product from public.products where id=v_product_id for share;
  if not found or v_product.slug<>v_item->>'sku' or v_product.name<>v_item->>'name' then
   raise exception using errcode='23503',message='CATALOG_GLOBAL_PRODUCT_MISMATCH';
  end if;
  if v_product.slug=any(v_skus) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_SKU';end if;
  select tpc.mapping_status into v_prior_status from public.tenant_product_catalog tpc
   where tpc.tenant_id=p_tenant_id and tpc.product_id=v_product_id for update;
  v_was_mapped:=found;
  insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
   mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at)
  values(p_tenant_id,v_product_id,p_version,true,'approved','owner_approved_explicit',v_evidence,p_actor_user_id,p_actor_user_id,now(),p_actor_user_id,now())
  on conflict(tenant_id,product_id) do update set catalog_version=excluded.catalog_version,is_active=true,
   mapping_status='approved',mapping_source=excluded.mapping_source,mapping_evidence_reference=excluded.mapping_evidence_reference,
   mapped_by=coalesce(public.tenant_product_catalog.mapped_by,excluded.mapped_by),mapped_at=coalesce(public.tenant_product_catalog.mapped_at,now()),
   approved_by=excluded.mapped_by,approved_at=now(),published_by=excluded.published_by,published_at=now();
  insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
   mapping_source,evidence_reference,actor_user_id)
  values(p_tenant_id,v_product_id,p_version,
   case when not v_was_mapped then 'mapped' when v_prior_status='pending_approval' then 'approved' else 'republished' end,
   'owner_approved_explicit',v_evidence,p_actor_user_id);
  v_product_ids:=array_append(v_product_ids,v_product_id);v_skus:=array_append(v_skus,v_product.slug);
  v_mapped_count:=v_mapped_count+1;
 end loop;
 foreach v_branch_id in array v_branch_ids loop
  foreach v_product_id in array v_product_ids loop
   insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,reason,version,updated_by)
   values(p_tenant_id,v_branch_id,v_product_id,true,'catalog_published',1,p_actor_user_id)
   on conflict(tenant_id,branch_id,product_id) do nothing;
  end loop;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_product_catalog_published','tenant_product_catalog',p_tenant_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'catalog_version',p_version,'product_ids',to_jsonb(v_product_ids),
   'branch_ids',to_jsonb(v_branch_ids),'mapping_count',v_mapped_count));
 return jsonb_build_object('tenantId',p_tenant_id,'catalogVersion',p_version,
  'mappedProductIds',to_jsonb(v_product_ids),'publishedBranches',to_jsonb(v_branch_ids),
  'exceptions','[]'::jsonb,'mappingSource','owner_approved_explicit');
end $catalog$;
revoke all on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) from public,anon,authenticated;
grant execute on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) to service_role;

do $policy$ declare t text; begin
 foreach t in array array['tenant_product_catalog','tenant_product_catalog_mapping_events','tenant_product_categories','tenant_product_modifier_options','branch_product_availability',
  'tenant_regions','pricing_policies','tenant_recipe_scopes','tenant_inventory_catalog','tenant_inventory_catalog_mapping_events',
  'recipe_bom_versions','recipe_bom_lines','recipe_change_requests','recipe_change_rollout_branches'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.tenant_product_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_product_catalog_mapping_events to service_role;
 revoke update,delete on public.tenant_inventory_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_inventory_catalog_mapping_events to service_role;
 revoke update,delete on public.recipe_bom_lines from service_role;
 grant select,insert on public.recipe_bom_lines to service_role;
end $policy$;

create or replace function public.save_recipe_bom(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_lines jsonb,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $save_bom$
declare
 v_latest integer;v_existing public.recipe_bom_versions%rowtype;v_line jsonb;
 v_inventory_item_id uuid;v_child_recipe_id uuid;v_quantity numeric;v_unit text;v_position integer;
 v_payload_sha256 text;v_line_count integer:=0;v_cycle boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='RECIPE_BOM_SERVICE_ROLE_REQUIRED';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='RECIPE_BOM_BRANCH_SCOPE_DENIED';
 end if;
 if p_version is null or p_version<1 or p_expected_version is null or p_expected_version<0
  or p_version<>p_expected_version+1 or coalesce(jsonb_typeof(p_lines),'')<>'array'
  or jsonb_array_length(p_lines)<1 or jsonb_array_length(p_lines)>200 then
  raise exception using errcode='22023',message='RECIPE_BOM_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_recipe_scopes s
  join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_BOM_TENANT_RECIPE_SCOPE_DENIED';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-bom',0));
 v_payload_sha256:=encode(extensions.digest(p_lines::text,'sha256'),'hex');
 select * into v_existing from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if found then
  if v_existing.payload_sha256<>v_payload_sha256 then
   raise exception using errcode='23505',message='RECIPE_BOM_VERSION_PAYLOAD_MISMATCH';
  end if;
  select count(*)::integer into v_line_count from public.recipe_bom_lines
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
  return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status',v_existing.status,
   'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',true);
 end if;
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 if v_latest<>p_expected_version then
  raise exception using errcode='40001',message='RECIPE_BOM_STALE_VERSION';
 end if;
 insert into public.recipe_bom_versions(tenant_id,recipe_id,version,status,payload_sha256,created_by)
 values(p_tenant_id,p_recipe_id,p_version,'draft',v_payload_sha256,p_actor_user_id);
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_inventory_item_id:=nullif(v_line->>'inventoryItemId','')::uuid;
  v_child_recipe_id:=nullif(v_line->>'childRecipeId','')::uuid;
  v_quantity:=nullif(v_line->>'quantity','')::numeric;
  v_unit:=nullif(left(btrim(coalesce(v_line->>'unit','')),32),'');
  v_position:=coalesce(nullif(v_line->>'position','')::integer,0);
  if num_nonnulls(v_inventory_item_id,v_child_recipe_id)<>1 or v_quantity is null or v_quantity<=0
   or v_unit is null or v_position<0 then
   raise exception using errcode='22023',message='RECIPE_BOM_LINE_INVALID';
  end if;
  if v_inventory_item_id is not null and not exists(select 1 from public.tenant_inventory_catalog ic
   where ic.tenant_id=p_tenant_id and ic.inventory_item_id=v_inventory_item_id and ic.is_active) then
   raise exception using errcode='42501',message='RECIPE_BOM_INVENTORY_SCOPE_DENIED';
  end if;
  if v_child_recipe_id is not null then
   if not exists(select 1 from public.tenant_recipe_scopes s where s.tenant_id=p_tenant_id
    and s.recipe_id=v_child_recipe_id and s.is_active) then
    raise exception using errcode='42501',message='RECIPE_BOM_CHILD_RECIPE_SCOPE_DENIED';
   end if;
   if not exists(select 1 from public.recipe_bom_versions v where v.tenant_id=p_tenant_id
    and v.recipe_id=v_child_recipe_id and v.status='active') then
    raise exception using errcode='23503',message='RECIPE_BOM_CHILD_RECIPE_NOT_ACTIVE';
   end if;
   with recursive recipe_tree(recipe_id) as (
    select v_child_recipe_id
    union
    select l.child_recipe_id
    from recipe_tree t
    join public.recipe_bom_versions v on v.tenant_id=p_tenant_id and v.recipe_id=t.recipe_id and v.status='active'
    join public.recipe_bom_lines l on l.tenant_id=v.tenant_id and l.recipe_id=v.recipe_id and l.version=v.version
    where l.child_recipe_id is not null
   )
   select exists(select 1 from recipe_tree where recipe_id=p_recipe_id) into v_cycle;
   if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
  end if;
  insert into public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id,child_recipe_id,quantity,unit,position)
  values(p_tenant_id,p_recipe_id,p_version,v_inventory_item_id,v_child_recipe_id,v_quantity,v_unit,v_position);
  v_line_count:=v_line_count+1;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe_bom_draft_saved','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,
   'expected_version',p_expected_version,'line_count',v_line_count,'payload_sha256',v_payload_sha256));
 return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status','draft',
  'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',false);
end;
$save_bom$;
revoke all on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) from public,anon,authenticated;
grant execute on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) to service_role;

drop function if exists public.resolve_effective_product_price(uuid,uuid,uuid,timestamptz);
create or replace function public.resolve_effective_product_price(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_business_at timestamptz
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_branch public.branches%rowtype;v_price public.pricing_policies%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='PRICING_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id;
 if not found or not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_PRODUCT_SCOPE_DENIED';end if;
 select * into v_price from public.pricing_policies p where p.tenant_id=p_tenant_id and p.product_id=p_product_id
  and p.effective_from<=p_business_at and (p.effective_to is null or p.effective_to>p_business_at)
  and (p.scope='branch' and p.branch_id=p_branch_id or p.scope='regional' and p.region_id=v_branch.region_id or p.scope='central')
 order by case p.scope when 'branch' then 1 when 'regional' then 2 else 3 end,p.effective_from desc limit 1;
 if not found then raise exception 'effective_price_not_found';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'productId',p_product_id,'priceIdr',v_price.price_idr,
  'scope',v_price.scope,'policyVersion',v_price.version,'effectiveFrom',v_price.effective_from);
end $$;
revoke all on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) to service_role;

create or replace function public.set_branch_product_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_available boolean,p_starts_at timestamptz,p_ends_at timestamptz,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_version integer;v_row public.branch_product_availability%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='BRANCH_PRODUCT_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active) then raise exception using errcode='42501',message='TENANT_PRODUCT_SCOPE_DENIED';end if;
 select version into v_version from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id for update;
 if not found then v_version:=0;end if;
 if v_version<>p_expected_version then raise exception using errcode='40001',message='BRANCH_AVAILABILITY_STALE_VERSION';end if;
 insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,starts_at,ends_at,reason,version,updated_by)
 values(p_tenant_id,p_branch_id,p_product_id,p_available,p_starts_at,p_ends_at,left(p_reason,500),v_version+1,p_actor_user_id)
 on conflict(tenant_id,branch_id,product_id) do update set is_available=excluded.is_available,starts_at=excluded.starts_at,
  ends_at=excluded.ends_at,reason=excluded.reason,version=excluded.version,updated_by=excluded.updated_by,updated_at=now()
 returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'branch_product_availability_changed','product',p_product_id::text,jsonb_build_object('branch_id',p_branch_id,'available',p_available,'version',v_row.version,'reason',p_reason));
 return jsonb_build_object('productId',v_row.product_id,'branchId',v_row.branch_id,'available',v_row.is_available,'version',v_row.version);
end $$;
revoke all on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) from public,anon,authenticated;
grant execute on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) to service_role;


create or replace function public.request_product_price_change(
 p_tenant_id uuid,p_actor_user_id uuid,p_scope text,p_branch_id uuid,p_region_id uuid,p_product_id uuid,
 p_price_idr bigint,p_effective_from date,p_reason text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_row public.pricing_change_requests%rowtype;v_role text;v_hash text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if p_scope not in ('central','regional','branch') or p_price_idr is null or p_price_idr<0 or p_effective_from is null
  or length(btrim(coalesce(p_reason,'')))<8 or length(btrim(coalesce(p_idempotency_key,'')))<8 then
  raise exception using errcode='22023',message='PRICING_CHANGE_INPUT_INVALID';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','head_ops') then raise exception using errcode='42501',message='PRICING_CHANGE_ROLE_DENIED';end if;
 if (p_scope='central' and (p_branch_id is not null or p_region_id is not null))
  or (p_scope='regional' and (p_branch_id is not null or p_region_id is null))
  or (p_scope='branch' and (p_branch_id is null or p_region_id is not null)) then
  raise exception using errcode='22023',message='PRICING_CHANGE_SCOPE_INVALID';end if;
 if p_branch_id is not null and not exists(select 1 from public.branches where id=p_branch_id and tenant_id=p_tenant_id)
  then raise exception using errcode='42501',message='PRICING_CHANGE_BRANCH_SCOPE_DENIED';end if;
 if p_region_id is not null and not exists(select 1 from public.tenant_regions where id=p_region_id and tenant_id=p_tenant_id)
  then raise exception using errcode='42501',message='PRICING_CHANGE_REGION_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_CHANGE_PRODUCT_SCOPE_DENIED';end if;
 v_hash:=encode(extensions.digest(jsonb_build_object('scope',p_scope,'branch',p_branch_id,'region',p_region_id,
  'product',p_product_id,'price',p_price_idr,'effective',p_effective_from,'reason',btrim(p_reason))::text,'sha256'),'hex');
 insert into public.pricing_change_requests(tenant_id,scope,branch_id,region_id,product_id,price_idr,effective_from,reason,idempotency_key,payload_sha256,requested_by)
 values(p_tenant_id,p_scope,p_branch_id,p_region_id,p_product_id,p_price_idr,p_effective_from,left(btrim(p_reason),1000),p_idempotency_key,v_hash,p_actor_user_id)
 on conflict(tenant_id,idempotency_key) do nothing returning * into v_row;
 if not found then
  select * into v_row from public.pricing_change_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for share;
  if v_row.payload_sha256<>v_hash then raise exception using errcode='23505',message='PRICING_CHANGE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status',v_row.status,'replayed',true);
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pricing.change.requested','pricing_change_request',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'scope',p_scope,'branch_id',p_branch_id,'region_id',p_region_id,'product_id',p_product_id,'price_idr',p_price_idr));
 return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status','pending_approval','replayed',false);
end $$;
revoke all on function public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text) from public,anon,authenticated;
grant execute on function public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text) to service_role;

create or replace function public.activate_recipe_version(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_effective_from date,
 p_expected_active_version integer,p_approval_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_req public.recipe_change_requests%rowtype;v_active integer;v_target public.recipe_bom_versions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_ACTIVATION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_ACTIVATION_BRANCH_SCOPE_DENIED';end if;
 select * into v_req from public.recipe_change_requests where id=p_approval_id and tenant_id=p_tenant_id and recipe_id=p_recipe_id
  and branch_id=p_branch_id and status='rolling_out' and approved_by=p_actor_user_id and proposed_bom_version=p_version for update;
 if not found then raise exception using errcode='42501',message='RECIPE_ACTIVATION_APPROVAL_REQUIRED';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-activate',0));
 select coalesce(max(version),0) into v_active from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active' for update;
 if v_active<>p_expected_active_version then raise exception using errcode='40001',message='RECIPE_ACTIVE_VERSION_STALE';end if;
 select * into v_target from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if not found or v_target.status<>'draft' then raise exception using errcode='55000',message='RECIPE_DRAFT_VERSION_NOT_FOUND';end if;
 if exists(select 1 from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active' and effective_from>=p_effective_from)
  then raise exception using errcode='22023',message='RECIPE_EFFECTIVE_DATE_NOT_AFTER_ACTIVE_VERSION';end if;
 update public.recipe_bom_versions set status='retired',effective_to=p_effective_from-1 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active';
 update public.recipe_bom_versions set status='active',effective_from=p_effective_from,effective_to=null,approved_by=p_actor_user_id,approved_at=now()
  where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.version.activated','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,'previous_active_version',v_active,'effective_from',p_effective_from,'approval_id',p_approval_id));
 return jsonb_build_object('recipeId',p_recipe_id,'activeVersion',p_version,'effectiveFrom',p_effective_from,'historicalVersionsImmutable',true);
end $$;
revoke all on function public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid) from public,anon,authenticated;
grant execute on function public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid) to service_role;

create or replace function public.quote_menu_stock_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_service_date date,p_items jsonb,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_item jsonb;v_product uuid;v_qty integer;v_recipe uuid;v_bom integer;v_capacity numeric;
 v_rows jsonb:='[]'::jsonb;v_available boolean:=true;v_hash text;v_saved public.menu_stock_availability_quotes%rowtype;v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='MENU_STOCK_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='MENU_STOCK_BRANCH_SCOPE_DENIED';end if;
 if p_service_date is null or coalesce(jsonb_typeof(p_items),'')<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>100
  then raise exception using errcode='22023',message='MENU_STOCK_INPUT_INVALID';end if;
 if coalesce(length(btrim(p_idempotency_key)),0)>0 then
  v_hash:=encode(extensions.digest(jsonb_build_object('serviceDate',p_service_date,'items',p_items)::text,'sha256'),'hex');
  select * into v_saved from public.menu_stock_availability_quotes where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key for share;
  if found then if v_saved.payload_sha256<>v_hash then raise exception using errcode='23505',message='MENU_STOCK_IDEMPOTENCY_MISMATCH';end if;
   return v_saved.result||jsonb_build_object('replayed',true);end if;
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_product:=nullif(v_item->>'productId','')::uuid;v_qty:=nullif(v_item->>'quantity','')::integer;
  if v_product is null or v_qty is null or v_qty<1 then raise exception using errcode='22023',message='MENU_STOCK_ITEM_INVALID';end if;
  v_capacity:=0;
  if exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=v_product and is_active)
   and exists(select 1 from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=v_product
    and is_available and (starts_at is null or starts_at<=p_service_date::timestamptz) and (ends_at is null or ends_at>p_service_date::timestamptz)) then
   select r.id,bv.version into v_recipe,v_bom from public.recipes r
    join public.tenant_recipe_scopes s on s.recipe_id=r.id and s.product_id=r.product_id and s.tenant_id=p_tenant_id and s.is_active
    join public.recipe_bom_versions bv on bv.tenant_id=s.tenant_id and bv.recipe_id=s.recipe_id and bv.status='active'
     and bv.effective_from<=p_service_date and (bv.effective_to is null or bv.effective_to>=p_service_date)
    where r.product_id=v_product and r.status='active' and r.effective_from<=p_service_date and (r.effective_to is null or r.effective_to>=p_service_date)
    order by r.version desc,bv.version desc limit 1;
   if found then
    with recursive expanded(recipe_id,bom_version,output_qty,depth,path) as (
     select v_recipe,v_bom,1::numeric,0,array[v_recipe]::uuid[]
     union all
     select l.child_recipe_id,cb.version,e.output_qty*l.quantity/pr.yield_quantity,e.depth+1,e.path||l.child_recipe_id
     from expanded e join public.recipes pr on pr.id=e.recipe_id
     join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
     join public.recipe_bom_versions cb on cb.tenant_id=p_tenant_id and cb.recipe_id=l.child_recipe_id and cb.status='active'
      and cb.effective_from<=p_service_date and (cb.effective_to is null or cb.effective_to>=p_service_date)
     where l.child_recipe_id is not null and e.depth<16 and not l.child_recipe_id=any(e.path)
    ), ingredients as (
     select l.inventory_item_id,sum(e.output_qty*l.quantity/r.yield_quantity)::numeric required_qty,l.unit,ii.unit base_unit
     from expanded e join public.recipes r on r.id=e.recipe_id
     join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
     join public.inventory_items ii on ii.id=l.inventory_item_id where l.inventory_item_id is not null
     group by l.inventory_item_id,l.unit,ii.unit
    )
    select coalesce(min(case when ing.unit<>ing.base_unit and cv.factor is null then 0
     else floor(greatest(coalesce(bi.on_hand,0)-coalesce(rv.reserved,0),0)/nullif(ing.required_qty*coalesce(cv.factor,1),0)) end),0)
    into v_capacity from ingredients ing
    left join public.branch_inventory bi on bi.branch_id=p_branch_id and bi.inventory_item_id=ing.inventory_item_id
    left join lateral(select c.factor from public.inventory_uom_conversions c where c.tenant_id=p_tenant_id
     and c.inventory_item_id=ing.inventory_item_id and c.from_unit=ing.unit and c.to_unit=ing.base_unit
     and c.effective_from<=p_service_date and (c.effective_to is null or c.effective_to>=p_service_date)
     order by c.effective_from desc limit 1) cv on true
    left join lateral(select sum(r.planned_quantity) reserved from public.production_prep_plan_reservations r
     where r.tenant_id=p_tenant_id and r.branch_id=p_branch_id and r.inventory_item_id=ing.inventory_item_id and r.status='reserved') rv on true;
   end if;
  end if;
  v_capacity:=coalesce(v_capacity,0);v_rows:=v_rows||jsonb_build_array(jsonb_build_object('productId',v_product,'requestedQuantity',v_qty,'availableQuantity',v_capacity));
  if v_capacity<v_qty then v_available:=false;end if;
 end loop;
 v_result:=jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'serviceDate',p_service_date,'available',v_available,'items',v_rows,'replayed',false);
 if coalesce(length(btrim(p_idempotency_key)),0)>0 then
  insert into public.menu_stock_availability_quotes(tenant_id,branch_id,idempotency_key,payload_sha256,result,created_by)
  values(p_tenant_id,p_branch_id,p_idempotency_key,v_hash,v_result,p_actor_user_id) on conflict(tenant_id,branch_id,idempotency_key) do nothing;
 end if;
 return v_result;
end $$;
revoke all on function public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text) from public,anon,authenticated;
grant execute on function public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text) to service_role;

create or replace function public.request_recipe_change(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_change_set jsonb,p_reason text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_row public.recipe_change_requests%rowtype;v_lines jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_CHANGE_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_CHANGE_BRANCH_SCOPE_DENIED';end if;
 v_lines:=coalesce(p_change_set->'lines',p_change_set->'ingredients');
 if coalesce(jsonb_typeof(p_change_set),'')<>'object' or coalesce(jsonb_typeof(v_lines),'')<>'array' or jsonb_array_length(v_lines)<1
  or length(btrim(coalesce(p_reason,'')))<8 or length(btrim(coalesce(p_idempotency_key,'')))<8 then
  raise exception using errcode='22023',message='RECIPE_CHANGE_INPUT_INVALID';end if;
 if not exists(select 1 from public.tenant_recipe_scopes s join public.tenant_product_catalog c
  on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_CHANGE_RECIPE_SCOPE_DENIED';end if;
 insert into public.recipe_change_requests(tenant_id,branch_id,recipe_id,created_by,change_set,reason,effective_from,status,version,idempotency_key)
 values(p_tenant_id,p_branch_id,p_recipe_id,p_actor_user_id,p_change_set,left(btrim(p_reason),1000),
  coalesce(nullif(p_change_set->>'effectiveFrom','')::date,current_date),'draft',1,p_idempotency_key)
 on conflict(tenant_id,idempotency_key) do nothing returning * into v_row;
 if not found then
  select * into v_row from public.recipe_change_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for share;
  if v_row.recipe_id<>p_recipe_id or v_row.branch_id<>p_branch_id or v_row.change_set<>p_change_set then
   raise exception using errcode='23505',message='RECIPE_CHANGE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status',v_row.status,'version',v_row.version,'replayed',true);
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.change.requested','recipe_change_request',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'recipe_id',p_recipe_id,'reason',p_reason));
 return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status','draft','version',1,'replayed',false);
end $$;
revoke all on function public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text) from public,anon,authenticated;
grant execute on function public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text) to service_role;

create or replace function public.approve_and_rollout_recipe_change(
 p_tenant_id uuid,p_actor_user_id uuid,p_request_id uuid,p_decision text,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_req public.recipe_change_requests%rowtype;v_role text;v_lines jsonb;v_latest integer;v_active integer;v_new integer;v_ack jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_ROLLOUT_SERVICE_ROLE_REQUIRED';end if;
 if p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8 or p_expected_version<1 then
  raise exception using errcode='22023',message='RECIPE_ROLLOUT_INPUT_INVALID';end if;
 select * into v_req from public.recipe_change_requests where id=p_request_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='RECIPE_CHANGE_REQUEST_NOT_FOUND';end if;
 if v_req.version<>p_expected_version then raise exception using errcode='40001',message='RECIPE_CHANGE_STALE_VERSION';end if;
 if v_req.status<>'draft' then raise exception using errcode='55000',message='RECIPE_CHANGE_NOT_PENDING';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','head_ops') or v_req.created_by=p_actor_user_id then
  raise exception using errcode='42501',message='RECIPE_CHANGE_APPROVER_REQUIRED';end if;
 if p_decision='reject' then
  update public.recipe_change_requests set status='rejected',approved_by=p_actor_user_id,approved_at=now(),
   decision_reason=left(p_reason,1000),version=version+1 where id=p_request_id returning * into v_req;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'recipe.change.rejected','recipe_change_request',p_request_id::text,jsonb_build_object('tenant_id',p_tenant_id,'reason',p_reason));
  return jsonb_build_object('requestId',p_request_id,'status','rejected','version',v_req.version,'branchAcknowledgements','[]'::jsonb);
 end if;
 v_lines:=coalesce(v_req.change_set->'lines',v_req.change_set->'ingredients');
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=v_req.recipe_id;
 select coalesce(max(version),0) into v_active from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=v_req.recipe_id and status='active';
 v_new:=v_latest+1;
 update public.recipe_change_requests set status='rolling_out',approved_by=p_actor_user_id,approved_at=now(),
  decision_reason=left(p_reason,1000),proposed_bom_version=v_new,version=version+1 where id=p_request_id returning * into v_req;
 perform public.save_recipe_bom(p_tenant_id,v_req.branch_id,p_actor_user_id,v_req.recipe_id,v_new,v_lines,v_latest);
 perform public.activate_recipe_version(p_tenant_id,v_req.branch_id,p_actor_user_id,v_req.recipe_id,v_new,
  coalesce(v_req.effective_from,current_date),v_active,p_request_id);
 insert into public.recipe_change_rollout_branches(tenant_id,request_id,branch_id,status)
 select p_tenant_id,p_request_id,b.id,'pending' from public.branches b where b.tenant_id=p_tenant_id
 on conflict(request_id,branch_id) do nothing;
 select coalesce(jsonb_agg(jsonb_build_object('branchId',branch_id,'status',status) order by branch_id),'[]'::jsonb)
 into v_ack from public.recipe_change_rollout_branches where tenant_id=p_tenant_id and request_id=p_request_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.change.rollout.started','recipe_change_request',p_request_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'bom_version',v_new,'branch_acknowledgements',v_ack));
 return jsonb_build_object('requestId',p_request_id,'status','rolling_out','version',v_req.version,
  'bomVersion',v_new,'branchAcknowledgements',v_ack,'replayed',false);
end $$;
revoke all on function public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer) to service_role;

commit;
