# Applied migration source provenance — 2026-12-12

## Authority and scope
- Supabase project: `higoadrzxnhzbbwhdbmh`
- Branch under reconciliation: `staging`
- Applied history count at inspection: 141
- Source SQL files in this integration branch: 142
- All 141 applied history versions now have a matching source filename prefix.
- The sole source version not yet applied is the new ACL/POS resolver migration `20261212110000`; it remains pending review and must not be applied until acceptance gates pass.

## Restored procurement / Finance SQL sources

The following files were restored from the reviewed source branch `forward/staging-6abb78ef-finance-procurement-pos-20261211`. Their contents are the exact SQL sources corresponding to the applied history records. The historical Cash gate file already existed on staging and was byte-identical to the reviewed source branch.

| Applied version | Recorded migration name | Source file | Bytes | Applied SQL MD5 |
|---|---|---|---:|---|
| `20261212063325` | `20261211220000_procurement_supplier_invoice_intake` | `20261212063325_20261211220000_procurement_supplier_invoice_intake.sql` | 9,716 | `294ff5a481fef2c03c242f4a23b48a0b` |
| `20261212063328` | `20261211220100_procurement_supplier_three_way_ap` | `20261212063328_20261211220100_procurement_supplier_three_way_ap.sql` | 23,891 | `0bf6dcf798ad128c38e678da8c6f4340` |
| `20261212063330` | `20261211220200_procurement_supplier_payment_settlement` | `20261212063330_20261211220200_procurement_supplier_payment_settlement.sql` | 15,280 | `8fa0a57d2c43c051962ca937bc1847f3` |
| `20261212063333` | `20261211220300_pos_historical_cash_finance_approval_gate` | `20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql` | 34,165 | `c4108dc5392428a7150fada952b63655` |
| `20261212063335` | `20261212100000_procurement_ap_tenant_scoped_coa` | `20261212063335_20261212100000_procurement_ap_tenant_scoped_coa.sql` | 26,501 | `23fae6bb5668aa7d4817f5546db868ca` |
| `20261212070155` | `procurement_ap_owner_mapping_approver` | `20261212070155_procurement_ap_owner_mapping_approver.sql` | 4,511 | `20f876dfa010e658a8faeeeae1153e3b` |

## Safety
- These six migrations are already applied in staging. Restoring their source files is provenance repair only.
- Do not edit `supabase_migrations.schema_migrations`.
- Do not re-apply these six migrations.
- The new `20261212110000` migration is not applied and must remain pending until disposable replay, independent SQL review, and staging acceptance are complete.
- Staging and production data were not mutated during this source restoration.
