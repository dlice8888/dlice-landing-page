# Staging migration provenance reconciliation — 2026-12-06

## Snapshot

- Supabase staging project: `higoadrzxnhzbbwhdbmh`
- Staging branch head: `158ab9904a76479fc76f5d9aa30dd50623766014`
- Applied rows in `supabase_migrations.schema_migrations`: **122**
- Migration source files on staging branch: **118**

## Applied migrations whose exact source files were absent

The following applied source files are restored byte-for-byte from open PR #215 head `facaa8c566958dafb6a379c9ef141f9e8a8295c0`:

| Applied version | Source file | Purpose |
|---|---|---|
| `20261204171235` | `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql` | Prevent historical cash backfill from posting without a unique OPEN fiscal period |
| `20261204173137` | `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql` | Controlled prior-period adjustment request, approval and posting |
| `20261204194610` | `20261204194610_enforce_historical_cash_materiality_at_posting.sql` | Enforce materiality at posting time |

This PR restores source provenance only. It does not re-run these migrations or mutate the staging database.

## Duplicate migration-history pairs requiring further review

Three pairs have two applied history versions but one timestamp-prefixed source file in the current repository:

| Earlier applied version/name | Later applied version/name | Current source file |
|---|---|---|
| `20261129171431 / pos_cash_tender_receipt_finance_finalization` | `20261129172425 / 20261130102000_pos_cash_tender_receipt_finance_finalization` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` |
| `20261129171529 / kds_ticket_item_tenant_scope` | `20261129172429 / 20261130102500_kds_ticket_item_tenant_scope` | `20261130102500_kds_ticket_item_tenant_scope.sql` |
| `20261129172109 / admin_profile_audited_security_definer_owner_guard` | `20261129172431 / 20261130103000_admin_profile_audited_security_definer_owner_guard` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` |

Do not assume that the SQL bodies are identical merely because the names correspond. The original applied source for the earlier version must be recovered or the duplicate application must be proven harmless from historical commit/artifact evidence. Do not delete or rewrite migration history rows.

## Source files not recorded as applied

These two files exist on staging but do not have matching applied migration names:

- `20261129133000_pos_single_cash_tender_allocation.sql`
- `20261205150000_audited_branch_manager_sales_admin_activation.sql`

They are deliberately not included in this provenance-only PR. Their status must be classified as pending, superseded, or intentionally unapplied before any migration replay.

## Release controls

- No SQL is executed against staging by this PR.
- No `supabase_migrations.schema_migrations` rows are inserted, updated or deleted.
- No production database, secret, environment variable, deployment, or Edge Function is changed.
- Migration replay remains gated on resolution of the duplicate pairs and disposition of the two unapplied source files.


## 2026-12-06 exact-source hash reconciliation update

The following Git blob IDs were independently fetched from both PR #227's restoration branch and PR #215 head `facaa8c566958dafb6a379c9ef141f9e8a8295c0`. Each pair is byte-identical:

| Source file | Git blob SHA-1 | Finding |
|---|---|---|
| `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql` | `915dc92b1cc241eba867ccb931ecab67669d25a0` | Exact restoration proven |
| `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql` | `25f47c726f4c6d2ae0a02346c06194672fe7945a` | Exact restoration proven |
| `20261204194610_enforce_historical_cash_materiality_at_posting.sql` | `40c35a8fca112775c670103d965ca06c93feceb3` | Exact restoration proven |
| `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` | Current later-named source matches PR #215 |
| `20261130102500_kds_ticket_item_tenant_scope.sql` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` | Current later-named source matches PR #215 |
| `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` | Current later-named source matches PR #215 |

**Important limitation:** the first applied version in each duplicate pair (versions `20261129171431`, `20261129171529`, `20261129172109`) has no separately recovered original source in the compared repository refs. The hashes above prove the later-named source is consistent with PR #215; they do **not** prove the earlier applied SQL bodies were identical. Therefore the duplicate-history disposition remains **BLOCKED / unresolved**. No history row may be deleted, renamed, or edited to make counts align.

## Disposition of the two source files without applied history rows

A read-only query against staging project `higoadrzxnhzbbwhdbmh` confirmed neither version `20261129133000` nor `20261205150000` is present in `supabase_migrations.schema_migrations`.

1. `20261129133000_pos_single_cash_tender_allocation.sql` — source Git blob `d0d65927fd3154a58f5997a5fc1043faeb8571d9`. The target function `public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)` exists on staging, and its current definition includes tender insertion. However, the live function body is not byte-identical to this migration body (10,542 vs 10,326 body characters in the read-only comparison). This is evidence of later evolution, not proof that replaying the old migration is safe. Disposition: **do not replay; classify as likely superseded/forward-fixed, pending a function-body lineage diff against the applied 2026-12-03 migrations**.
2. `20261205150000_audited_branch_manager_sales_admin_activation.sql` — source Git blob `d6bfbd01f1bba52049fb205815f15caef667a8f2`. The target RPC `public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)` is absent from staging. The source is hard-scoped to branch code `QA-TENANT-B`; it is not a general workforce activation migration. Disposition: **unapplied QA-specific feature source; do not replay into staging until its intended QA-only lifecycle and security review are approved, or replace with a parameterized/generalized design in a new migration**.

## Read-only staging verification

- Applied history still reports 122 rows; source branch baseline in the original audit reports 118 files.
- The three restored migration versions are present in applied history.
- The six duplicate-pair history versions are present exactly as listed above.
- The two versions without applied history rows remain absent.
- `public.hr_employee_records` exists but contains 0 rows. It has columns for tenant, Auth user, employee number, primary branch, job position and employment status. The workforce gap is therefore **empty employee lifecycle data / missing account-to-employee activation**, not a missing base table.
- The current staging PR #226 and #227 heads remain unmerged; no migration, schema, data, Edge deployment or release flag was changed during this audit.

## Required next provenance gate

Before staging replay, recover or reconstruct the three earlier duplicate migration bodies from an authoritative immutable artifact (CI artifact, deployment bundle, commit object, or database catalog evidence), compare their effects against the later source and current schema, and record a reviewer-approved disposition. Separately diff the live POS function against all applied forward-fix migrations. Keep the QA-only branch-manager activation migration out of general staging replay until redesigned or explicitly scoped to a disposable QA fixture.


## Disposable replay evidence — 2026-12-06

- Exact PR head: `5dccd2e01c26167f47c9112ac9cb746f8d7b8662`.
- GitHub Actions run: `47599990208` — **completed / SUCCESS**.
- Job: `migration-replay` (`145925821402`) — **completed / SUCCESS**.
- Disposable local Supabase replay completed, followed by **27 pgTAP files / 1,810 assertions / PASS**.
- Additional runtime-style database probes in the job passed: cash-drawer reconciliation with zero variance; two-session concurrent shift close produced exactly one close snapshot and audit event; preallocated cash tender finalized once with immutable receipt, Finance journal and audit/idempotency; POS sale dispatched one tenant-scoped KDS ticket and consumed tenant BOM exactly once on duplicate replay.
- This is repository/disposable-database evidence only. It does not prove the current staging database is safe to replay, resolve the three missing earlier duplicate migration bodies, or authorize staging/production mutation.
- PR #227's Vercel preview was separately reported **Ready** at deployment `8w3AMqVMVN9oLRtAujKFYDRk2WxH`; this is a preview deployment, not production release or E6 operational acceptance.

## Current gate decision

Disposable migration replay is now **PASS** at the exact head above. Staging replay remains **BLOCKED** pending authoritative recovery/reconstruction and review of the three earlier duplicate migration bodies, plus the live POS function forward-fix lineage diff. The QA-only branch-manager activation migration remains excluded from general staging replay. No staging migration or release flag was changed by this run.



## HR lifecycle staging read-only verification — 2026-12-06

Project: `higoadrzxnhzbbwhdbmh`. Read-only SQL inspection only; no records or schema were changed.

- `hr_employee_records`: table exists, RLS enabled, 0 rows.
- `hr_employee_lifecycle_events`: table exists, RLS enabled, 0 rows; UPDATE/DELETE rejected by append-only trigger.
- `hr_leave_requests`: 0 rows; `hr_timesheets`: 0 rows.
- `tenant_memberships`: 73 rows; `branch_assignments`: 39 rows.
- `hr_create_employee_record` and `hr_apply_employee_lifecycle_event` exist as SECURITY INVOKER functions with empty search_path. EXECUTE is denied to `anon` and `authenticated`, granted to `service_role` only.
- Employee creation requires a separate active admin actor and an already-existing employee-side active tenant membership, active branch assignment and active admin profile matching the job position. The RPC creates a hire event and audit record atomically; idempotency collision checks are present.
- Lifecycle RPC supports transfer, position change, leave start/end, offboarding request, termination and reactivation; it requires an independent active admin actor and rejects future-effective changes unless a scheduled worker is implemented.

### HR gap classification

The zero employee/event rows are not evidence of a missing schema. They indicate that no employee records have been provisioned and that the current hire RPC is not a complete staff-onboarding workflow: it depends on membership, branch assignment and admin profile being created beforehand. The missing integration to prove/build is the authorized onboarding orchestrator (identity/account provisioning or invitation, tenant membership, branch assignment, admin profile/role, employee record and hire audit) plus authenticated UI/Edge action and end-to-end tests. Do not seed fake employees or change auth metadata directly in SQL. Future-dated lifecycle events also remain blocked until a trusted scheduled worker exists.

RLS is enabled but `FORCE ROW LEVEL SECURITY` is false on both HR tables; this is not by itself a finding of exposure, but owner/service-role bypass behavior must be included in security review and tests.



### HR audit clarification — UI and Edge routes already exist

A source review of the exact audit branch confirms the previous paragraph's wording must be narrowed: the employee lifecycle UI and Edge actions are already present in `erp.html` and `supabase/functions/dlice-orders/index.ts` (`erp-hr-create-employee-record`, `erp-hr-apply-employee-lifecycle-event`). They are currently guarded by a Platform Owner-only 423 gate while tenant-isolation validation remains unreleased, and the Edge handler also verifies branch access before using the branch's database-derived tenant ID. The UI creates employee records only from already-assigned staff.

The remaining gap is therefore **not absence of the UI/Edge routes**. It is the upstream onboarding orchestration and operational acceptance: no candidate-to-Auth invitation/account lifecycle adapter has been proven, no membership + branch assignment + admin profile + employee record are provisioned as one governed hire workflow, and no authenticated staging E2E has exercised these actions. The recruitment/offboarding/training/performance module in `src/hr-recruitment-training-performance-workflows.mjs` is adapter-driven domain logic; its own documentation still lists concrete Supabase adapters, authenticated Edge routes, canonical schemas, approval UX and staging E2E as remaining acceptance. Do not duplicate the existing lifecycle UI/routes; implement the missing orchestrator/adapters and role policy only after tenant-isolation release criteria are met.
