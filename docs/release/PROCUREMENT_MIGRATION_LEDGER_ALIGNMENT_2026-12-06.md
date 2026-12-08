# Procurement migration ledger alignment — 2026-12-06

## Applied migration

- Supabase project: staging `higoadrzxnhzbbwhdbmh`
- Ledger version: `20261206063012`
- Ledger name: `procurement_po_approval`
- Original approved source: PR #224, `20261205151704_procurement_po_approval.sql`
- Source Git blob SHA-1: `30ef086d776352f76eaf9776001f91d90e2e0b6b`
- Applied through the Supabase migration API after PR #224 was merged to staging.

The Supabase migration API assigned version `20261206063012`. To prevent future repository migration replay from treating the original filename as a second unapplied migration, this follow-up renames the source file to `20261206063012_procurement_po_approval.sql`. The SQL content is unchanged; old and new Git blob SHA-1 values are identical.

## Read-only post-apply verification

The staging migration ledger contains exactly `20261206063012 / procurement_po_approval`. The PO approval schema is present, including PO version/submission/issue/approval columns, `procurement_purchase_order_approval_policies`, and `procurement_purchase_order_transitions`.

At verification time:
- Purchase orders: 0
- PO approval policies: 0
- PO transition records: 0
- Procurement approval events: 0

The migration is applied, but procurement operational acceptance is **not** claimed. The authenticated PO→GRN→AP/Finance workflow still requires the independently approved policy, distinct Tenant Owner actors, a requester, and a separate Finance identity. No purchase order, receipt, invoice, or Finance posting was created by this migration.

## Safety

- No second SQL replay is required or authorized for this migration.
- Do not alter or delete the migration history row.
- No production database or deployment was changed.
