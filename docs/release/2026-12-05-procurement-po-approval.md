# Procurement purchase-order approval

The PO approval migration adds versioned, idempotent transitions for submit,
approve, reject, issue and cancel. Approval re-reads branch/category/value
policies, requires active tenant membership and branch assignment, prevents
self-approval, and records the policy snapshot and audit event atomically.

No policy is seeded. A Tenant Owner must create a draft policy and a different
active Tenant Owner must approve it before a PO can be submitted or decided.
Finance approval requires the policy's configured role and any distinct
approvers required by the policy. Without a matching approved policy, the
transition fails closed.

Tenant B access is limited to the requisition create/submit flow, branch-scoped
PO listing, policy creation/approval, and PO transitions. The remaining
procurement actions stay behind the tenant-isolation gate. Every allowed route
must check active membership permissions and branch scope before reading or
mutating data, and the approval RPC independently enforces tenant scope,
separation of duties, and policy-role requirements.

Validate the candidate with the disposable local Supabase replay workflow,
including all repository migrations, pgTAP tests, route-level contracts, and
local Edge tenant-isolation acceptance before requesting promotion. The pgTAP
suite also verifies requisition conversion derives the generated PO line total.
This is not staging promotion approval. After promotion deploys the migration
and Edge Function, two distinct active Tenant Owners must create and approve the
staging QA policy. Then run the manual staging acceptance with the existing
authorized Tenant B requester and a separate Finance identity; do not seed a
default policy or use unconfirmed, shared, or platform-owner identities as the
Finance approver.

## 2026-12-05 local follow-up

Scope: D07-F05/F06, purchase-order draft, submit, approval, issue and cancel.
The source worktree was based on commit `f014ee9693cc5b65163c5b14a1eacbb75db7d878`.
The implementation was published to PR #224 as commit
`0efcd4773d4cc6cdbafed8a5a88290459363545a`.

Local-only evidence:

- All 119 repository migrations replayed in disposable local Supabase.
- `supabase test db`: 28 files, 1,872 pgTAP assertions, PASS.
- PO workflow and tenant-isolation contracts: 12 tests, PASS.
- Procurement receiving and requisition contracts: PASS.
- Local Edge acceptance: Tenant B policy creation retry returns the original
  policy; branch-scoped listing and independent approval pass; cross-tenant
  policy and PO access are denied; Tenant B/Finance PO path passes.
- `node scripts/quality-checks.mjs`: PASS.
- `git diff --check`: PASS.
- Full repository contract suite: 745 tests, PASS.

The updated source and route surface include a branch-scoped approval-policy
list, a tenant-scoped idempotency key for policy creation, and an ERP view for
drafting, reviewing and independently approving policies. The policy table
remains forced-RLS and service-role-only; Edge branch authorization and
tenant-derived filtering are retained. The candidate migration was replayed
from zero and all database tests passed.

Status: PARTIAL. The source and disposable-local checks pass, but CI has not
passed on the published head yet. Both migration-replay checks and the
procurement contracts passed, but static-checks failed because the auth action
probe still expected 259 handlers after this route added the 260th. The
probe's expected inventory and its contract are corrected in the follow-up;
the updated head must pass CI before merge. No staging or production runtime
was accessed, and no staging transaction, Finance reconciliation, or PO-to-GRN
E2E is claimed. PR #224 remains blocked until CI passes on the corrected head
and separately authorized staging acceptance and reconciliation evidence is
retained.

The migration is forward-only; this batch did not add or test a down migration.
Do not delete policy, transition, or audit rows to recover. Any post-promotion
correction must use a replay-tested forward migration, or a separately approved
restore using the [backup/restore drill](../implementation/BACKUP_RESTORE_DRILL.md)
with staging migration history reconciled first.
