# Procurement AP migration source provenance — 2026-12-16

This PR restores the exact source files for five migration versions already recorded as applied in Supabase Staging. The source SQL is copied byte-for-byte from the integrated Procurement source branch. It does not apply DDL to Staging or modify `schema_migrations`.

| Applied version | Migration source | Domain |
|---|---|---|
| `20261212063325` | `20261212063325_20261211220000_procurement_supplier_invoice_intake.sql` | Procurement & Supplier |
| `20261212063328` | `20261212063328_20261211220100_procurement_supplier_three_way_ap.sql` | Procurement & Supplier |
| `20261212063330` | `20261212063330_20261211220200_procurement_supplier_payment_settlement.sql` | Procurement & Supplier / Finance |
| `20261212063335` | `20261212063335_20261212100000_procurement_ap_tenant_scoped_coa.sql` | Finance & Accounting |
| `20261212070155` | `20261212070155_procurement_ap_owner_mapping_approver.sql` | Procurement & Supplier / Finance |

The five accompanying pgTAP files provide disposable replay coverage for tenant-scoped COA, owner mapping/approver, supplier invoice intake, three-way match and payment settlement.

## Safety invariants
- These five versions are already applied in Staging; do not reapply them.
- Never edit `supabase_migrations.schema_migrations` manually.
- No Production mutation, stock posting, payment or finance journal is created by this provenance repair.
- Exact-head disposable replay and source/history reconciliation must pass before merge.

Crosswalk: https://github.com/dlice8888/dlice-landing-page/blob/reconcile/canonical-18-domains-20261212/docs/audit/OPEN_PR_CROSSWALK_20261216.md
Owner issue: #170.
