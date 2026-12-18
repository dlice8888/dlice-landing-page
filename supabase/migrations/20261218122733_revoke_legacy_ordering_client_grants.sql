-- Reassert the server-only ACL contract for legacy ordering and payment tables.
-- Source migrations already declare these tables server-only; live ACL drift
-- Generated with Supabase CLI v2.122.0 via migration new; based on Staging HEAD
-- 553e0b4e69da60b8de4a4d6d0d90176637a963ec. Candidate is not yet applied.
-- showed explicit anon/authenticated grants. No policies or service_role grants
-- are changed by this forward-only repair.
BEGIN;

REVOKE ALL PRIVILEGES ON TABLE
  public.admin_audit_logs,
  public.admin_profiles,
  public.funnel_daily_metrics,
  public.notification_log,
  public.order_items,
  public.order_reservations,
  public.order_status_history,
  public.orders,
  public.payment_records,
  public.payment_settings,
  public.product_capacity,
  public.request_rate_limits
FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
  r record;
  checked_count integer := 0;
BEGIN
  FOR r IN
    SELECT c.oid, c.relname, c.relrowsecurity
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND c.relname = ANY (ARRAY[
        'admin_audit_logs', 'admin_profiles', 'funnel_daily_metrics',
        'notification_log', 'order_items', 'order_reservations',
        'order_status_history', 'orders', 'payment_records',
        'payment_settings', 'product_capacity', 'request_rate_limits'
      ])
    ORDER BY c.relname
  LOOP
    checked_count := checked_count + 1;
    IF NOT r.relrowsecurity THEN
      RAISE EXCEPTION 'RLS is not enabled on public.%', r.relname;
    END IF;
    IF has_table_privilege('anon', r.oid, 'SELECT')
      OR has_table_privilege('anon', r.oid, 'INSERT')
      OR has_table_privilege('anon', r.oid, 'UPDATE')
      OR has_table_privilege('anon', r.oid, 'DELETE')
      OR has_table_privilege('authenticated', r.oid, 'SELECT')
      OR has_table_privilege('authenticated', r.oid, 'INSERT')
      OR has_table_privilege('authenticated', r.oid, 'UPDATE')
      OR has_table_privilege('authenticated', r.oid, 'DELETE') THEN
      RAISE EXCEPTION 'Direct client ACL remains on public.%', r.relname;
    END IF;
    IF NOT has_table_privilege('service_role', r.oid, 'SELECT')
      OR NOT has_table_privilege('service_role', r.oid, 'INSERT')
      OR NOT has_table_privilege('service_role', r.oid, 'UPDATE')
      OR NOT has_table_privilege('service_role', r.oid, 'DELETE') THEN
      RAISE EXCEPTION 'service_role DML privilege missing on public.%', r.relname;
    END IF;
  END LOOP;
  IF checked_count <> 12 THEN
    RAISE EXCEPTION 'Expected 12 server-only tables, found %', checked_count;
  END IF;
END
$verify$;

COMMIT;
