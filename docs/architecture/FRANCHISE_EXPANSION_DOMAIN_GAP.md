# Domain 13 — Franchise & Expansion

Status: **GAP / NOT BUILT** (2026-12-27)

This document records the current source-of-truth gap. It is not a franchise feature implementation and must not be represented as complete.

## Scope to be specified

The repository does not yet contain a complete, approved franchise operating model covering:
- Franchise application, due diligence and approval.
- Franchise agreement, territory exclusivity and renewal.
- Initial fee, royalty, marketing levy and settlement rules.
- Franchisee onboarding, tenant/branch provisioning and ownership transfer.
- Brand standards, menu/catalog governance and mandatory operational controls.
- Franchise audits, corrective actions, suspension and termination.
- Expansion pipeline, site feasibility, opening readiness and post-opening performance.

No commercial terms, percentages, territory rules or approval authorities are inferred by this document.

## Fail-closed constraints

Until the Owner approves the franchise policy and its legal/finance dependencies:
- Do not create a franchise tenant, branch, user, membership or permission fixture.
- Do not enable public tenant routing or self-service franchise provisioning.
- Do not expose franchise commercial data across tenants.
- Do not infer franchise status from tenant labels or client-supplied metadata.
- Keep tenant isolation and public tenant routing release gates closed.

## Required dependencies

1. Domain 16 SaaS Tenant Management: tenant lifecycle, provisioning audit and ownership.
2. Domain 15 Admin & Access Control: Owner approval and franchisee jobdesk boundaries.
3. Domain 11 Finance & Accounting: fee/royalty/levy ledger, receivables and settlement.
4. Domain 18 Quality / Compliance / Security: tenant isolation, legal audit trail and release gates.
5. Domain 14 BI & Analytics: expansion pipeline and branch performance reporting.

## Acceptance evidence before implementation can be marked PARTIAL/DONE

- Owner-approved franchise policy and legal agreement schema.
- Tenant/branch provisioning RPC with immutable actor, approval and source audit.
- RLS/ACL and cross-tenant negative probes.
- Finance ledger and reconciliation tests for every approved fee/royalty class.
- Franchisee onboarding E2E and termination/suspension lifecycle.
- Expansion pipeline and opening-readiness E2E.
- Authenticated E6 with database reconciliation on the same exact SHA.

Until those artifacts exist, the correct status remains GAP / NOT BUILT.
