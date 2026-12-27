# Quality, Food Safety, Recall and Supplier CAPA — Release Gates

**Current state: PARTIAL / design + orchestration only. Not release-ready.**

The Domain 18 port preserves the pure workflow orchestration, RPC adapter contract, unit tests, schema draft, adapter SQL draft and pgTAP draft from the legacy Quality workflow branch. It deliberately does not introduce active `supabase/migrations` files, Edge actions, Storage buckets or business data.

## Required before DONE

1. **Domain schema:** generate official timestamped migrations through the approved Supabase CLI workflow. Tables must have tenant/branch composite FKs, RLS, restrictive grants, idempotency keys, immutable inspection/recall/CAPA evidence and explicit retention.
2. **Policy authority:** only approved, effective tenant/branch/product-class policies can drive temperature and allergen acceptance. No global thresholds or client-supplied approval.
3. **Food traceability:** lot lineage must derive from posted receipts/production and map to affected orders/branches server-side. Caller-supplied impact lists are not authoritative.
4. **Quarantine and release:** out-of-policy inspection or recall quarantines in the same database transaction. Release requires independent authorized approval; recalled lots are never releasable.
5. **Supplier CAPA:** major/critical findings quarantine received quantity. CAPA submitter cannot verify own CAPA. Verification and release must be separate immutable events.
6. **Edge/API:** expose only authenticated, tenant-scoped actions; service-role RPCs stay server-side; no browser-trusted tenant, branch, policy, disposition or evidence reference.
7. **Evidence storage:** private Storage bucket, signed upload/read path, content hash, MIME/size limits, tenant-scoped object key, no public URL; audit record stores immutable checksum and actor.
8. **Tests:** disposable PostgreSQL replay, pgTAP RLS/grants/immutability/negative tenant probes, Node unit tests, Edge auth/tenant probes, and authenticated QA E6 with DB reconciliation.
9. **Operations:** UI for inspection, recall, supplier quality and CAPA; role/permission mapping; branch procedures; audit export; incident/recall closure evidence.

## Safety constraints

- Do not promote the SQL drafts as migrations or apply them directly.
- Do not run real recall/quarantine or supplier CAPA records in hosted Staging until an explicit QA mutation confirmation and test fixture plan are approved.
- Keep tenant isolation and public tenant routing release flags closed until P01–P15 and E6 pass on the same exact SHA.
- This feature must not alter inventory or Finance balances until the approved atomic workflow and reconciliation are implemented.
