# Procurement ACL pin candidate disposition — 2026-12-28

The candidate `20261228190000_reassert_procurement_supplier_payment_rpc_acl.sql` from the Domain 07 work was preserved byte-for-byte as `20261228190000_reassert_procurement_supplier_payment_rpc_acl_redundant_candidate.sql` in this non-executable archive.

It is intentionally not an active migration version. Its only behavior repeated the ACL revoke and checks already included in `20261228120000_procurement_supplier_settlement_verified_evidence.sql`. The verified-evidence migration now asserts, in the same transaction, that:
- legacy hash-only `procurement_reconcile_supplier_payment(uuid,text,text,uuid)` has no EXECUTE for service_role, anon or authenticated;
- `procurement_reconcile_supplier_payment_verified(...)` is executable by service_role only.

The focused pgTAP test `supabase/tests/procurement_supplier_payment_rpc_acl.test.sql` independently verifies the legacy RPC is disabled. Removing the redundant second version avoids adding a migration number without unique schema behavior.

No applied migration was edited and no hosted migration was executed.
