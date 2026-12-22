# DLC-HQ supplementary Staging evidence — payment proof objects and database security

Date: 2026-12-22  
Project: `higoadrzxnhzbbwhdbmh` (Staging only)  
Candidate branch: `feat/dlc-hq-shared-daily-sku-capacity`

## Payment proof object existence

The four active/pending payment proof paths were joined against the actual private Storage bucket `dlice-payment-proofs`. All four objects exist:
- Three `paid` records, Rp220,000 each: object exists, private JPEG, 67,037 bytes; verifier and verification timestamp exist.
- One `pending_verification` record, Rp220,000: object exists, private JPEG, 67,037 bytes; verifier and verification timestamp are absent.
- Two `superseded` records have no proof path and point to their paid replacement.

This improves the earlier evidence classification: proof object existence is now confirmed, not merely a non-null path. Object metadata does not establish image authenticity, bank credit, account identity, transaction date, or actual receipt of funds. The proof images were not opened or inferred. The three paid records still require bank-statement/deposit evidence and approved Finance settlement/journal reconciliation. The pending record remains unverified.

## Supabase security / performance scan

Read-only `get_issues` scan of Staging surfaced:

1. **Warning — Leaked Password Protection disabled.** Project-level Auth configuration remediation remains open.
2. **Warning — authenticated SECURITY DEFINER function:** `public.pos_resolve_tenant_account_type(uuid)` is executable by authenticated users. Source inspection confirms it requires `auth.uid()`, checks either the platform-owner app_metadata boolean or an active membership in the requested tenant, and returns only the active/trial tenant account type. This is guarded, but its exposure should remain on the security review list until all callers and the intended API contract are confirmed.
3. **Info — capacity policy RLS without policies:** `branch_product_daily_capacity_policy` has RLS enabled, no policies, and direct SELECT is denied to anon/authenticated while service_role SELECT is allowed. This is consistent with a server-only configuration table; the lint notice does not imply public read access.
4. **Performance — 436 unindexed foreign-key findings** across the wider schema. This is a broader backlog; indexes should be prioritized using query plans and workload, not blindly added in this feature patch.

No Auth configuration, function grant, RLS policy, payment row, Storage object, settlement, or journal was changed.
