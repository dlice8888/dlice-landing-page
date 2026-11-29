-- Allow the service-role-backed Edge Function to invoke the audited profile RPC
-- without granting service_role broad SELECT access to auth.users.
-- The RPC remains service_role-only and requires an active Platform Owner identity.
CREATE OR REPLACE FUNCTION public.dlice_create_admin_profile_audited(p_actor_user_id uuid, p_target_user_id uuid, p_username text, p_display_name text, p_permissions jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_next_permissions jsonb;
  v_existing public.admin_profiles%ROWTYPE;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.admin_profiles ap
       JOIN auth.users u ON u.id=ap.user_id
       WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active IS TRUE
         AND u.raw_app_meta_data->'platform_owner' = 'true'::jsonb
     )
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_target_user_id)
     OR p_username IS NULL OR length(p_username) < 3 OR length(p_username) > 32
     OR p_username !~ '^[a-z0-9._-]+$'
     OR p_display_name IS NULL OR length(trim(p_display_name)) < 1 OR length(p_display_name) > 120
  THEN
    RAISE EXCEPTION 'invalid_admin_profile_details' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_permissions) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_permissions) > 13
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(p_permissions) AS item(value)
       WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'string'
         OR item.value #>> '{}' NOT IN (
           'orders','catalog','finance','reports','settings','staff','branches',
           'inventory','procurement','pos','audit','hr','production'
         )
     )
  THEN
    RAISE EXCEPTION 'invalid_permissions' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(permission ORDER BY permission),'[]'::jsonb)
    INTO v_next_permissions
  FROM (
    SELECT DISTINCT value AS permission
    FROM jsonb_array_elements_text(p_permissions) AS permissions(value)
  ) normalized;

  SELECT * INTO v_existing
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.username=p_username
       AND v_existing.role='sales_admin'
       AND v_existing.display_name=p_display_name
       AND v_existing.is_active IS TRUE
       AND coalesce(v_existing.permissions,'[]'::jsonb)=v_next_permissions
    THEN
      RETURN jsonb_build_object('ok',true,'changed',false,'user_id',p_target_user_id);
    END IF;
    RAISE EXCEPTION 'admin_profile_conflict' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.admin_profiles
    (user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
  VALUES
    (p_target_user_id,p_username,'sales_admin',p_display_name,true,v_next_permissions,now(),now());

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'create_admin_account','admin_profile',p_target_user_id::text,
     jsonb_build_object('before',NULL,'after',jsonb_build_object(
       'username',p_username,'role','sales_admin','display_name',p_display_name,
       'is_active',true,'permissions',v_next_permissions)));

  RETURN jsonb_build_object('ok',true,'changed',true,'user_id',p_target_user_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb) TO service_role;;