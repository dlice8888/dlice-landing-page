# Supplier Invoice Intake — 2026-12-05

## Evidence status

**PARTIAL — local implementation and acceptance verified; staging and end-to-end AP reconciliation remain blocked.**

PRD traceability: Section 7, “Three-way match: PO, receipt, supplier invoice.” Supplier proof intake is implemented. Tenant-user matching and approval remain behind the per-action tenant-scope gate until separately accepted. This batch does not implement AP posting or supplier payment.

## Delivered

- Added a private `dlice-supplier-invoice-proofs` bucket with a 5 MiB limit and PDF/JPEG/PNG/WebP allowlist.
- Added proof SHA-256, MIME type and size metadata, plus a service-role-only `procurement_receive_supplier_invoice` RPC. The RPC validates active tenant/branch membership and permission, branch assignment, supplier ownership, eligible PO scope, storage object metadata, idempotency and unique supplier invoice number; invoice creation and audit insertion share one transaction.
- Added the tenant-user invoice list and intake actions. These require active tenant membership and either tenant-owner/admin scope or a current active branch assignment. Invoice match and approval remain gated pending their own tenant-scope acceptance.
- Added the ERP intake form with private proof upload and browser-side retry-key persistence for an unchanged payload.
- Kept the migration additive and existing invoice records intact. No production or staging data/configuration was changed.

## Migration recovery strategy

The migration adds nullable proof metadata columns, creates/updates a private bucket, and adds a new RPC; it does not rewrite existing invoice rows. There is intentionally no destructive down migration because uploaded invoice evidence and audit history are business records.

If the Edge Function must be rolled back, restore the previous function version or keep the new actions behind the tenant-scope gate. Retain the schema and private objects. Investigate/reconcile any uploaded object without a corresponding invoice before removing it; apply schema corrections as a forward migration.

## Verification

- Full disposable local migration replay completed successfully.
- `supabase test db`: **28 files, 1,833 pgTAP assertions passed**, including schema/ACL, valid receipt, identical retry, payload-mismatch conflict, duplicate invoice number, cross-tenant branch, unassigned branch and cross-branch PO cases.
- Local Edge runtime probe: **PASS**. Tenant A upload returned 201; identical replay returned 200 with the same invoice ID; changed payload with the same key returned 409; Tenant A and Tenant B saw only their own invoice lists; cross-tenant creates and reads returned 403.
- Repository contract tests and quality checks passed. Deno tenant-permission tests and Edge type-check passed.
- No staging runtime acceptance was run. No production systems were accessed or changed.

## Remaining acceptance

- **BLOCKED:** Deploy to staging and repeat positive/negative runtime acceptance against the verified QA Standard and QA Reseller identities; preserve their configured tenant identities.
- **BLOCKED:** Tenant-scope acceptance for invoice match and independent approval.
- **NOT BUILT / NOT EVIDENCED:** AP journal posting, supplier payment, and full PO→GRN→invoice→Finance reconciliation. Do not mark the overall Procure-to-Pay workflow DONE.
- **BLOCKED:** Merge readiness pending staging evidence, match/approval acceptance, exact-HEAD CI, and Finance reconciliation.
