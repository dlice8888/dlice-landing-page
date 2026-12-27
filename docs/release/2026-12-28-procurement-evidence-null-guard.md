# Procurement supplier settlement evidence — source hardening note

Date: 2026-12-28  
Domain owner: 07 — Procurement & Supplier  
Migration: `20261228120000_procurement_supplier_settlement_verified_evidence.sql`

## Defect and correction

The evidence metadata table CHECK previously accepted a tuple with a non-null object path but NULL MIME type or byte size. PostgreSQL CHECK constraints accept UNKNOWN, so an incomplete tuple could pass the table-level constraint. The source migration now explicitly requires both `evidence_mime_type IS NOT NULL` and `evidence_size_bytes IS NOT NULL` whenever the object path is populated.

The byte-verification Edge Function also requires the submitted confirmed amount to be decimal digits only before numeric conversion. This rejects alternate numeric representations such as exponent notation before the safe-integer check.

## Verification

- pgTAP now inspects the stored constraint definition for both non-null predicates.
- The Node Edge contract verifies the metadata guard and decimal-digit-only amount validation.
- Deno proof-validation tests continue to verify actual streamed bytes, MIME signatures, byte limits and SHA-256 digest binding.

## Release boundary

Migration `20261228120000` remains source-only and is not applied to hosted Staging. No migration history repair, hosted apply, Auth change, supplier payment, invoice settlement, Edge deployment, release-gate opening or Production change is performed by this patch.

Before first application, the full disposable migration replay, PostgreSQL 17 backup/restore rehearsal, 150-branch concurrency and protected Staging acceptance must pass on the same exact commit.