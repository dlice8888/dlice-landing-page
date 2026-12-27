# November 2026 migration and integration source disposition

This archive preserves historical source snapshots from omnibus PR #164. Archived SQL is provenance only and is not an executable Supabase migration.

| Source candidate | Disposition | Canonical Staging source / owner |
|---|---|---|
| `20261129172425` POS cash-tender receipt/finance alias | Archived as the original alias snapshot; SQL is equivalent to the canonical migration apart from the final semicolon. | `20261129171431_pos_cash_tender_receipt_finance_finalization.sql` |
| `20261129172429` KDS ticket-item tenant-scope alias | Archived as the original alias snapshot; SQL is equivalent to the canonical migration apart from the final semicolon. | `20261129171529_kds_ticket_item_tenant_scope.sql` |
| `20261129172431` Admin profile audited security-definer alias | Archived as the original alias snapshot; SQL is equivalent to the canonical migration apart from the final semicolon. | `20261129172109_admin_profile_audited_security_definer_owner_guard.sql` |
| `20261129133000_pos_single_cash_tender_allocation.sql` | Superseded and archived. This candidate consumes tenant BOM/raw materials at POS checkout. Current production model issues raw materials only at production-batch completion and consumes finished goods through the deferred ledger trigger; applying the old checkout BOM path could double-consume stock. | Current POS/production model in Staging; no re-application. |
| `20261129170000_catalog_publication_active_product_guard.sql` | Older, weaker catalog publication guard archived. It lacks the later explicit client-role RLS/revoke protections. | Hardened canonical migration `20261129170000_catalog_publication_active_product_guard.sql` in Staging and Domain 05 #496. |
| `20261129104922_20261129100000_order_management_workflows.sql` | Active source remains in Staging; PR #164 version differs only in comments. | Canonical Order Management migration in Staging; related tests owned by #284. |
| `20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | Active source remains in Staging; PR #164 version differs only by a trailing semicolon. | Canonical POS migration in Staging / Domain 02 #452. |
| `20261129171529_kds_ticket_item_tenant_scope.sql` | Active source remains in Staging; PR #164 version differs only by a trailing semicolon. | Canonical Kitchen & Production migration in Staging / Domain 04 #484. |
| `20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | Active source remains in Staging; PR #164 version differs only by a trailing semicolon. | Canonical Admin & Access Control migration in Staging / Domain 15. |

The three Order Management tests from #164 are retained in canonical Domain 03 PR #284:
- `supabase/tests/order_management_cancellation_cutoff.test.sql`
- `supabase/tests/order_management_workflows.test.sql`
- `tests/contracts/order-timezone-cutoff.test.mjs`

The four standalone workflow files from #164 are intentionally not restored. Their jobs are consolidated into the single master workflow `.github/workflows/dlice-master-staging-acceptance.yml`.

## Safety state

- No hosted migration was applied while creating this archive.
- The archived tenant-BOM-at-checkout candidate is not approved for replay.
- Keep release gates closed until protected P01–P15 and authenticated E6 are actually PASS.
