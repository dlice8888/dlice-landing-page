# Procurement / Finance applied migration source provenance — 2026-12-12

## Staging authority
- Project: `higoadrzxnhzbbwhdbmh`
- Frozen staging source baseline: `6abb78ef2a6dc88a01280eabead9db81ad66bc66`
- Source of truth for applied SQL: read-only `supabase_migrations.schema_migrations.statements[1]`.
- No writes to migration history and no migration re-application.

## Exact byte reconciliation
The following source files were compared directly against the SQL statement stored for the corresponding applied version. The first five matched exactly. The sixth candidate differed; its source was reconstructed from the stored applied SQL statement and replaced on this branch.

| Applied version | Recorded migration name | Source bytes | Applied SQL MD5 | Result |
|---|---|---:|---|---|
| `20261212063325` | `20261211220000_procurement_supplier_invoice_intake` | 9,716 | `294ff5a481fef2c03c242f4a23b48a0b` | Exact |
| `20261212063328` | `20261211220100_procurement_supplier_three_way_ap` | 23,891 | `0bf6dcf798ad128c38e678da8c6f4340` | Exact |
| `20261212063330` | `20261211220200_procurement_supplier_payment_settlement` | 15,280 | `8fa0a57d2c43c051962ca937bc1847f3` | Exact |
| `20261212063333` | `20261211220300_pos_historical_cash_finance_approval_gate` | 34,165 | `c4108dc5392428a7150fada952b63655` | Exact; Finance-owned source is also PR #283 |
| `20261212063335` | `20261212100000_procurement_ap_tenant_scoped_coa` | 26,501 | `23fae6bb5668aa7d4817f5546db868ca` | Exact |
| `20261212070155` | `procurement_ap_owner_mapping_approver` | 4,511 | `20f876dfa010e658a8faeeeae1153e3b` | Exact; reconstructed from applied history |

## Correct source filenames
- `20261212063325_20261211220000_procurement_supplier_invoice_intake.sql`
- `20261212063328_20261211220100_procurement_supplier_three_way_ap.sql`
- `20261212063330_20261211220200_procurement_supplier_payment_settlement.sql`
- `20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql`
- `20261212063335_20261212100000_procurement_ap_tenant_scoped_coa.sql`
- `20261212070155_procurement_ap_owner_mapping_approver.sql`

## Ownership and safety
- Procurement PR #279 owns invoice intake, three-way match, AP preparation/posting, supplier payment, settlement, and the AP-specific tenant mapping workflow.
- Finance PR #283 owns the historical Cash Finance approval gate source. The identical file remains temporarily on #279 for stacked clean replay; merge #283 first so it is no longer a delta in #279.
- All six versions are already applied in staging. These are source restorations only. Do not re-apply, do not edit `schema_migrations`, and do not treat clean disposable replay as permission to mutate staging.
- The supplier settlement evidence remains a caller-supplied SHA-256 value; it is not yet proof that uploaded bytes were hashed or that a bank/provider settlement response was independently verified.
