-- Defense-in-depth: the service-role catalog publication RPC must reject inactive global products.
-- This migration is additive; it replaces only the existing publication function body and preserves its ACL.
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
  if not found or not v_product.is_active or v_product.slug<>v_item->>'sku' or v_product.name<>v_item->>'name' then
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

-- The global product master is server-only. Public catalog reads are served by the
-- authorized Edge Function; browsers must never query public.products directly.
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.products FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_columns text;
BEGIN
  SELECT string_agg(format('%I', attname), ', ' ORDER BY attnum)
    INTO v_columns
  FROM pg_attribute
  WHERE attrelid = 'public.products'::regclass
    AND attnum > 0
    AND NOT attisdropped;

  IF v_columns IS NOT NULL THEN
    EXECUTE format(
      'REVOKE ALL PRIVILEGES (%s) ON TABLE public.products FROM PUBLIC, anon, authenticated',
      v_columns
    );
  END IF;
END
$$;

DROP POLICY IF EXISTS products_deny_client_roles ON public.products;
CREATE POLICY products_deny_client_roles
  ON public.products
  AS RESTRICTIVE
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

GRANT SELECT ON TABLE public.products TO service_role;
