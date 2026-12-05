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
