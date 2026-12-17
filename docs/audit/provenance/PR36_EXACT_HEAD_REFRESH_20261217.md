# PR36 exact-head provenance refresh — 2026-12-17

## Scope and immutable target

- Repository: `dlice8888/dlice-landing-page`
- Target branch: `staging`
- Target commit: `553e0b4e69da60b8de4a4d6d0d90176637a963ec`
- Recursive Git tree: 971 entries; `truncated=false`
- Migration source files in target tree: 163

This report supersedes prior presence summaries that were generated against older Staging snapshots. It is an exact-head verification report, not a declaration that all provenance or release gates are closed.

## File occurrence presence

The 16 existing PR36 file-manifest batches contain 3,245 path occurrences across 36 PR identities. Comparing each occurrence's `new_blob_sha` to the exact target tree yields:

| Classification | Occurrences |
|---|---:|
| Exact blob present at target HEAD | 2,563 |
| Path exists, blob differs | 430 |
| Path absent from target tree | 252 |
| Total | 3,245 |

The 682 non-exact occurrences require per-path disposition. A differing blob may be a later edit or superseding implementation; an absent path may be deleted, renamed, or never ported. Neither class is automatically a loss or safe to discard.

The prior manifest records 165 occurrences without a patch payload. Existing FNV-1a fingerprints are diagnostic, not cryptographic patch fingerprints. GitHub PR-wide patch retrieval also omits some large/binary/truncated file patches. No synthetic fingerprint is substituted. The 165 missing patch payloads remain open until actual patch bytes can be recovered or a deterministic old/new blob diff can be generated and independently verified.

## SQL occurrence and source/applied evidence

The two existing SQL occurrence batches contain 614 PR-level migration occurrences across 20 PR identities.

| Classification | Occurrences |
|---|---:|
| Patch payload available | 581 |
| Patch payload unavailable | 33 |
| Exact blob present at target HEAD | 540 |
| Path exists with different blob | 8 |
| Path absent from target tree | 66 |

The source/applied crosswalk reports 163 source migration files, 163 applied history versions, 163 filename/version matches, and zero unmatched applied versions. This proves migration version parity only; it does not prove SQL body equivalence, dependency order, or that PR-level migration occurrences are safe to replay.

### Duplicate and conflict evidence

- 167 blob-identity groups have repeated occurrences, covering 584 occurrences. These are identical Git blob identity groups and candidates for deduplicating source ownership; they are not instructions to execute the same migration repeatedly.
- Nine migration paths contain multiple distinct blob identities across PR occurrences and require explicit source-body conflict resolution:
  - `supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql`
  - `supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql`
  - `supabase/migrations/20261129171431_pos_cash_tender_receipt_finance_finalization.sql`
  - `supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql`
  - `supabase/migrations/20261129172109_admin_profile_audited_security_definer_owner_guard.sql`
  - `supabase/migrations/20261128102000_executive_approval_center.sql`
  - `supabase/migrations/20261128103500_order_state_transition_atomic.sql`
  - `supabase/migrations/20261129050000_menu_recipe_workflows.sql`
  - `supabase/migrations/20261204194610_enforce_historical_cash_materiality_at_posting.sql`
- Dependency classification is `NOT_PARSED` for all 614 occurrences. The 163-row source/applied crosswalk also does not contain parsed dependency edges.
- Duplicate/conflict classification is still pending in the source ledgers; the counts above are independent blob/path analysis, not a completed SQL-body disposition.

## Staging database read-only reconciliation

Verified directly against Supabase project `higoadrzxnhzbbwhdbmh`:

| Measurement | Actual |
|---|---:|
| Applied migrations | 163 |
| Public tables | 253 |
| Public tables with RLS enabled | 253 |
| Orders | 7 |
| Order items | 21 |
| Order timeline events | 0 |
| Order notification outbox | 0 |
| Online order idempotency | 0 |
| Purchase requisitions | 0 |
| Purchase orders | 0 |
| Purchase receipts | 0 |
| Production batches | 0 |
| Production consumptions | 0 |
| Production batch outputs | 0 |
| Finished Goods movements | 0 |
| HR employee records | 0 |
| Finance journal entries | 166 |

RLS enablement coverage does not establish policy correctness or tenant isolation. Empty operational tables mean E6 business transaction reconciliation has not been demonstrated.

## PR disposition status

The existing 36-row disposition register explicitly labels itself provisional and not merge authorization. Its recorded target HEAD is stale and it does not close every path with exact-head receiver evidence. It includes PRs targeting `main`, draft branches, closed-unmerged PRs, and multi-domain umbrella branches. Those cannot be bulk-merged into Staging as-is.

Each PR must receive a file-level KEEP, ABSORB, SUPERSEDED, or BLOCKED decision. Each unique change must map to one of the maximum 18 canonical workflow owners and have receiver blob proof at the exact target commit.

## CI and release gates

Current exact-head push runs for `553e0b4e...`:
- Feature acceptance and Midtrans contracts: PASS
- Free quality checks: PASS
- E6 fixture-cleanup workflow: FAILURE

Keep:
- `TENANT_ISOLATION_RELEASED=false`
- `PUBLIC_TENANT_ROUTING_RELEASED=false`

Production remains audit-only. No PR merges, force updates, or migration replays were performed in this audit refresh.

## Required closure work

1. Recover or deterministically reconstruct all 165 unavailable file patches; compute a cryptographic fingerprint over actual patch bytes.
2. Build the complete per-file manifest with PR base/head, status, previous path, old/new blob SHA, old/new byte size, and verified patch SHA-256.
3. Parse the SQL bodies for all 163 target migration files and all 614 PR occurrences; generate explicit dependency edges, SQL fingerprints, duplicate/conflict classifications, and applied-history links.
4. Resolve the nine conflicting migration paths and select one canonical executable source per migration.
5. Assign exactly one canonical workflow owner to every unique file/SQL change; prove each receiver blob is present at the exact Staging HEAD.
6. Close every PR disposition using file-level evidence, then create/rebase at most 18 workflow-owner PRs.
7. Merge sequentially only after exact-head CI, disposable PostgreSQL replay, authenticated P01–P09, E6 E2E, and ledger/stock/settlement reconciliation pass.
8. Do not replay the 163 migrations already applied. Apply only verified, new, dependency-ordered migrations after the source/target diff is proven.
