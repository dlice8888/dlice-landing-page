# November 2026 migration and integration source disposition

This archive preserves historical source snapshots from omnibus PR #164/#221. Archived SQL is provenance only and is not an executable Supabase migration.

| Source candidate | Disposition | Canonical Staging source / owner |
|---|---|---|
| `20261129172425` POS cash-tender receipt/Finance alias | Archived as the original alias snapshot; it is equivalent to the canonical migration apart from the final semicolon. | Applied canonical `20261129171431_pos_cash_tender_receipt_finance_finalization.sql`; Domain 02 #452 |
| `20261129172429` KDS ticket-item tenant-scope alias | Archived as the original alias snapshot; it is equivalent to the canonical migration apart from the final semicolon. | Applied canonical `20261129171529_kds_ticket_item_tenant_scope.sql`; Domain 04 #484 |
| `20261129172431` Admin profile audited security-definer alias | Archived as the original alias snapshot; it is equivalent to the canonical migration apart from the final semicolon. | Applied canonical `20261129172109_admin_profile_audited_security_definer_owner_guard.sql`; Domain 15 #490 |
| `20261129133000_pos_single_cash_tender_allocation.sql` tenant-BOM candidate | Superseded and archived. It consumes tenant BOM/raw materials at POS checkout. Current inventory model issues raw materials at production-batch completion and consumes finished goods through the ledger; replaying the old checkout BOM path could double-consume stock. | Current Staging POS/production model; no re-application. Domain 02 #452 preserves the candidate bytes. |
| `20261129170000_catalog_publication_active_product_guard.sql` pre-hardening candidate | Older, weaker guard archived; it lacks the later explicit client-role RLS/revoke protections. The hardened canonical version is source-only and remains pending hosted application. | Hardened source migration `20261129170000_catalog_publication_active_product_guard.sql`; Domain 05 #513. |
| `20261129104922_20261129100000_order_management_workflows.sql` | Active source remains in Staging; PR #164 variant differs only in comments. | Canonical Order migration in Staging; related tests owned by Domain 03 #284. |
| `20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | Active and remote-applied source remains in Staging; PR #164 variant differs only by a trailing semicolon. | Canonical POS migration in Staging / Domain 02 #452. |
| `20261129171529_kds_ticket_item_tenant_scope.sql` | Active and remote-applied source remains in Staging; PR #164 variant differs only by a trailing semicolon. | Canonical Kitchen migration in Staging / Domain 04 #484. |
| `20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | Active and remote-applied source remains in Staging; PR #164 variant differs only by a trailing semicolon. | Canonical Admin migration in Staging / Domain 15 #490. |

## Domain 03 tests transferred from #164

The following Order Management tests are retained in canonical Domain 03 PR #284 and run as part of exact-head acceptance:
- `supabase/tests/order_management_cancellation_cutoff.test.sql`
- `supabase/tests/order_management_workflows.test.sql`
- `tests/contracts/order-timezone-cutoff.test.mjs`

## Workflow disposition

The four standalone workflow files from #164 are intentionally not restored. Their jobs are consolidated into the single master workflow `.github/workflows/dlice-master-staging-acceptance.yml`. The historical total audit from #221 is retained at `docs/audit/archive/2026-12-05/STAGING_TOTAL_AUDIT_2026-12-05.md`.

## Current migration inventory

Read-only Staging inventory as of this archive:
- Source: 184 unique migration versions.
- Remote applied: 180.
- Remote-only: 0.
- Exact source-only set: `20261129170000`, `20261223160000`, `20261224120000`, `20261227162100`.

If Domain 07 #279 merges its additional forward ACL migration `20261228190000`, the source baseline becomes 185 with five pending versions. The OIDC archive candidate `20261216005000` remains outside the executable migration directory and does not affect either count.

## Safety state

- No hosted migration was applied while creating this archive.
- The archived tenant-BOM-at-checkout candidate is not approved for replay.
- Keep release gates closed until protected P01–P15 and authenticated E6 are actually PASS.
- Production, Auth identities, payment settings and business transactions remain unchanged.
