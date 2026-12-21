-- These tables are intentionally service-role-only. Keep RLS enabled and
-- add an explicit RESTRICTIVE deny layer for browser roles. The absence of
-- client grants is retained; this migration does not grant any privileges.
-- service_role and postgres are deliberately excluded and retain their
-- existing server-side access paths.
DO $migration$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'products',
    'online_order_idempotency',
    'procurement_purchase_order_approval_policies',
    'procurement_purchase_order_transitions'
  ]
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname = v_table
        AND c.relkind = 'r'
        AND c.relrowsecurity
    ) THEN
      RAISE EXCEPTION 'Expected RLS-enabled public table missing: %', v_table;
    END IF;
  END LOOP;
END
$migration$;

CREATE POLICY products_deny_client_roles
  ON public.products
  AS RESTRICTIVE
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

CREATE POLICY online_order_idempotency_deny_client_roles
  ON public.online_order_idempotency
  AS RESTRICTIVE
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

CREATE POLICY procurement_purchase_order_approval_policies_deny_client_roles
  ON public.procurement_purchase_order_approval_policies
  AS RESTRICTIVE
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

CREATE POLICY procurement_purchase_order_transitions_deny_client_roles
  ON public.procurement_purchase_order_transitions
  AS RESTRICTIVE
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

COMMENT ON POLICY products_deny_client_roles ON public.products IS
  'Defense-in-depth: browser roles cannot access this service-role-only master table.';
COMMENT ON POLICY online_order_idempotency_deny_client_roles ON public.online_order_idempotency IS
  'Defense-in-depth: idempotency records are service-role-only.';
COMMENT ON POLICY procurement_purchase_order_approval_policies_deny_client_roles ON public.procurement_purchase_order_approval_policies IS
  'Defense-in-depth: procurement approval policy records are service-role-only.';
COMMENT ON POLICY procurement_purchase_order_transitions_deny_client_roles ON public.procurement_purchase_order_transitions IS
  'Defense-in-depth: procurement transition records are service-role-only.';
