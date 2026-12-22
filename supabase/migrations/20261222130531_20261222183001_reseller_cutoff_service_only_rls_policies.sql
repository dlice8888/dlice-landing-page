-- Explicit fail-closed policies for service-only reseller lifecycle tables.
-- service_role bypasses RLS and remains constrained by explicit table/function ACLs.
CREATE POLICY reseller_sales_order_provisional_items_deny_clients
  ON public.reseller_sales_order_provisional_items
  FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);

CREATE POLICY reseller_sales_order_edit_idempotency_deny_clients
  ON public.reseller_sales_order_edit_idempotency
  FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);

-- The scheduler wrapper executes as postgres; keep the private audit ledger
-- inaccessible to application roles while explicitly documenting its owner path.
CREATE POLICY reseller_cutoff_finalizer_runs_postgres_only
  ON internal.reseller_cutoff_finalizer_runs
  FOR ALL TO postgres
  USING (true) WITH CHECK (true);
