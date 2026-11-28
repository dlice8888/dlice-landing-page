-- DESIGN DRAFT ONLY — NOT A MIGRATION.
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
alter table public.branches add column if not exists region_id uuid references public.tenant_regions(id) on delete restrict;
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
 foreign key(region_id) references public.tenant_regions(id) on delete restrict,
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
create table if not exists public.recipe_change_rollout_branches (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 request_id uuid not null,branch_id uuid not null,
 status text not null default 'pending' check(status in ('pending','published','acknowledged','failed')),
 error text,updated_at timestamptz not null default now(),foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,request_id) references public.recipe_change_requests(tenant_id,id) on delete cascade,
 unique(request_id,branch_id)
);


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

rollback;