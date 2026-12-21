-- The Owner pricing importer verifies persisted policies through the service-role
-- PostgREST client after all writes have been performed through the authenticated
-- dlice-orders Edge Function. Keep client roles denied by RLS and grant only SELECT
-- to service_role; do not grant write privileges to the importer verification path.
grant select on table public.customer_price_policies to service_role;
