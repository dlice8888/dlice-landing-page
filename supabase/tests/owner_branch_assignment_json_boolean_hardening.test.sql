begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

select ok(
  to_regprocedure('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)') is not null,
  'Owner branch assignment RPC exists'
);
select ok(
  (select prosecdef from pg_proc where oid='public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure),
  'Owner branch assignment RPC is SECURITY DEFINER'
);
select ok(
  (select proconfig @> array['search_path=""'] from pg_proc where oid='public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure),
  'Owner branch assignment RPC pins an empty search_path'
);
select ok(
  lower(pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure))
    ~ 'raw_app_meta_data\s*->\s*''platform_owner''\s*\)\s*=\s*''true''::jsonb',
  'Owner authorization requires JSON boolean true'
);
select ok(
  position('raw_app_meta_data ->> ''platform_owner''' in
    pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)) = 0,
  'Owner authorization does not coerce string claims'
);
select ok(
  position('p_starts_on is null' in lower(pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure))) > 0,
  'assignment start date is mandatory'
);
select ok(
  not has_function_privilege('anon','public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)','execute'),
  'anon cannot execute Owner branch assignment RPC'
);
select ok(
  not has_function_privilege('authenticated','public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)','execute'),
  'authenticated cannot execute Owner branch assignment RPC'
);
select ok(
  has_function_privilege('service_role','public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)','execute'),
  'service_role can execute Owner branch assignment RPC'
);
select ok(
  position('admin_audit_logs' in pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)) > 0,
  'Owner branch assignment writes append-only audit evidence'
);


select ok(
  to_regprocedure('public.pos_resolve_tenant_account_type(uuid)') is not null,
  'POS tenant account resolver exists'
);
select ok(
  (select prosecdef from pg_proc where oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure),
  'POS tenant account resolver is SECURITY DEFINER'
);
select ok(
  (select proconfig @> array['search_path=""'] from pg_proc where oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure),
  'POS tenant account resolver pins an empty search_path'
);
select ok(
  lower(pg_get_functiondef('public.pos_resolve_tenant_account_type(uuid)'::regprocedure))
    ~ 'auth\.jwt\(\)\s*->\s*''app_metadata''\s*->\s*''platform_owner''\s*=\s*''true''::jsonb',
  'POS tenant account resolver requires JSON boolean true'
);
select ok(
  position('app_metadata'' ->> ''platform_owner''' in
    pg_get_functiondef('public.pos_resolve_tenant_account_type(uuid)'::regprocedure)) = 0,
  'POS tenant account resolver does not coerce string claims'
);
select ok(
  not has_function_privilege('anon','public.pos_resolve_tenant_account_type(uuid)','execute'),
  'anon cannot execute POS tenant account resolver'
);
select ok(
  has_function_privilege('authenticated','public.pos_resolve_tenant_account_type(uuid)','execute'),
  'authenticated can execute membership-scoped POS tenant account resolver'
);
select ok(
  not has_function_privilege('service_role','public.pos_resolve_tenant_account_type(uuid)','execute'),
  'service_role is not granted the browser-facing POS tenant account resolver'
);

select * from finish();
rollback;
