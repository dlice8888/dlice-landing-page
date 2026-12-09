-- Keep Auth user lookups inside tightly scoped service-role RPCs.
-- SECURITY DEFINER avoids granting broad SELECT on auth.users to service_role.
-- Every function already pins an empty search_path and performs explicit actor/tenant authorization.
ALTER FUNCTION public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz) SECURITY DEFINER;
ALTER FUNCTION public.dlice_accept_tenant_invite_atomic(uuid,text,text) SECURITY DEFINER;
ALTER FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) SECURITY DEFINER;

REVOKE ALL ON FUNCTION public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.dlice_accept_tenant_invite_atomic(uuid,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_accept_tenant_invite_atomic(uuid,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) TO service_role;
