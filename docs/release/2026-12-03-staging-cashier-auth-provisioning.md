# Staging cashier Auth provisioning and POS-only branch access — 2026-12-03

## Purpose

Complete the staff identity-to-branch authorization path without weakening tenant isolation or public tenant routing release gates.

## Auth identity provisioning

- Owner-only staff creation now requires a real, reachable Auth email.
- The Edge Function validates and normalizes that email, rejects the internal `@accounts.dlice.internal` alias, and provisions the Supabase Auth user under the exact email used by tenant invitation acceptance.
- Username remains a separate application identifier.
- Profile creation and audit remain on the existing audited server-side RPC path.
- No Auth metadata is written through SQL.

## Cashier/POS-only assignment

Migration `20261203140000_tenant_cashier_membership_access_atomic.sql` adds a narrowly scoped Owner-only transition. It requires:
- an existing confirmed Auth identity;
- an active accepted membership in the target tenant;
- exactly one effective active branch assignment;
- that assignment to reference the active Cashier job position with default permission `["pos"]`.

The transition atomically narrows tenant membership to role `cashier` and permissions `["pos"]`, narrows the global profile to `branch_worker` and permissions `["pos"]`, and records the audited profile mutation. It does not create a tenant membership or bypass invitation acceptance.

## Existing QA identity

The designated QA identity is already confirmed and has an active membership for the QA tenant. The acceptance workflow therefore does not issue a duplicate invitation. It performs a fresh official Auth passwordless login and verifies:
- POS shift access on `QA-DLICE-A`;
- denial on former branch `DLC-B001`;
- denial on second-tenant branch `QA-TENANT-B`;
- denial of staff assignment and inventory actions.

## Release gates and staging-only acceptance

- `TENANT_ISOLATION_RELEASED=false` remains unchanged.
- `PUBLIC_TENANT_ROUTING_RELEASED=false` remains unchanged.
- Tenant invite creation/acceptance remains HTTP 423 while tenant isolation is unreleased. No bypass is introduced.
- Manual acceptance workflow is restricted to this PR branch and GitHub Environment `staging`, verifies project ref `higoadrzxnhzbbwhdbmh`, and requires `confirm_staging_mutations=true`.
- No shared staging migration, Auth mutation, assignment mutation, merge, production change, or deployment is part of this source PR.

## Validation

- Disposable pgTAP tests cover Owner authorization, one active assignment, duplicate assignment rejection, role/permission narrowing, audit persistence, and replay behavior.
- Contract tests assert the real Auth email is used by both staff provisioning and the tenant invitation identity.
- Manual authenticated staging acceptance remains a separate required gate after the migration and Edge Function are deployed to staging.
