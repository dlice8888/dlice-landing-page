# Staging migration source recovery — 14 December 2026

## Purpose
Restore the exact SQL source files for already-applied Staging migration versions so a clean disposable database can replay the same 145-version history. This is repository provenance repair only.

## Applied history and source coverage
- Staging applied history: 145 versions through `20261212192430`.
- Prior Staging source tree: 138 SQL files.
- Restored into this candidate branch: 7 source files, bringing the replay set to 145.
- No `supabase_migrations.schema_migrations` rows were inserted, updated, or deleted.
- No migration was applied to the live Staging project by this change.

## Recovered source files
| Version | Source | Origin |
|---|---|---|
| `20261212063325` | `20261212063325_20261211220000_procurement_supplier_invoice_intake.sql` | PR #279 / #289 |
| `20261212063328` | `20261212063328_20261211220100_procurement_supplier_three_way_ap.sql` | PR #279 / #289 |
| `20261212063330` | `20261212063330_20261211220200_procurement_supplier_payment_settlement.sql` | PR #279 / #289 |
| `20261212063335` | `20261212063335_20261212100000_procurement_ap_tenant_scoped_coa.sql` | PR #279 / #289 |
| `20261212070155` | `20261212070155_procurement_ap_owner_mapping_approver.sql` | PR #279 / #289 |
| `20261212164649` | `20261212164649_20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc.sql` | PR #289 |
| `20261212192430` | `20261212192430_canonical_tenant_display_names.sql` | PR #291 |

## Security regression test changes in this candidate
- Converted the two security hardening `DO ... RAISE EXCEPTION` scripts to pgTAP with explicit plans.
- The aggregate ACL contract permits only the reviewed authenticated-only `public.pos_resolve_tenant_account_type(uuid)` exception and asserts anon/service_role cannot execute it.
- No privilege grants, RLS policies, or live data were changed.

## Required replay / ownership follow-up
- Clean disposable replay must apply all 145 files in timestamp order and pass all pgTAP files.
- CRM disposable replay, quality, KDS, REST deny, and feature/Midtrans checks must pass on this exact head.
- The five Procurement sources remain Procurement-owned; the ACL source remains Admin & Access-owned; tenant display source remains Tenant Management-owned. This temporary replay candidate is not permission to absorb or close those source PRs.
- Before any merge, split/port each recovered source into its receiving canonical domain PR and prove file-level equivalence.
- No live Staging apply, no production mutation, and no release-gate change is part of this candidate.
