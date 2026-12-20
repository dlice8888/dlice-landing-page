# ERP Position Workspace & Access Review (Staging)

Review date: 2026-12-20
Environment: Supabase Staging project `higoadrzxnhzbbwhdbmh`
Source: read-only catalog and policy queries; no business data or schema changed.

## Architecture
Landing Page, Login Page, and ERP remain three top-level surfaces. All position/jobdesk workspaces are views inside one ERP shell. Login/Auth/session integration remains deferred until the final phase.

## Canonical HR master reconciliation
The preview catalog now matches the 17 active rows in `public.job_positions`, using canonical UUID, code, title, department, job description, and `default_permissions` as read-only metadata. The initial invented preview labels (Assistant Branch Manager, Senior Cashier, etc.) were removed; they are not canonical positions.

Canonical active positions:
- Branch Manager (`branch_manager`)
- Shift Leader (`shift_lead`)
- Customer Service (`customer_service`)
- Finance Admin (`finance_clerk`)
- Finance Controller (`finance_controller`)
- Delivery Coordinator (`delivery_coordinator`)
- Internal Auditor (`internal_auditor`)
- Marketing & CRM (`marketing`)
- Owner / Direktur (`owner`)
- Area Manager (`area_manager`)
- Head of Operations (`head_ops`)
- HR / People Operations (`hr_manager`)
- Kitchen / Production Crew (`kitchen_staff`)
- Kitchen / Production Lead (`kitchen_lead`)
- Cashier / POS (`cashier`)
- Inventory Controller (`inventory_controller`)
- Procurement / Purchasing (`procurement_officer`)

All 17 were active at review time. Preview fixture metadata is not an HR write and does not seed or alter the master.

## Staging membership and assignment snapshot
Read-only aggregate snapshot:
- Job positions: 17 total / 17 active.
- Tenant memberships: 76 total — 5 active (2 `tenant_owner`, 1 `branch_manager`, 1 `cashier`, 1 `finance`) and 71 revoked. Active roles: `branch_manager` 1, `cashier` 1, `finance` 1, `tenant_owner` 2; revoked roles: `branch_manager` 37 and `tenant_admin` 34. Total rows = 76.
- Branch assignments: 42 total; 3 active across 3 users and 2 branches; 39 inactive across 37 users and 5 branches.
- Active assignment positions: Branch Manager 1, Cashier 1, Finance Controller 1. Each of the 3 active assignments joins to exactly one active tenant membership for the same user and branch tenant; 0 active assignment/membership scope mismatches were returned. Their tenant roles and permission arrays align with the corresponding position defaults. This is not evidence that all 17 positions have provisioned users.

## Canonical default permission matrix
The `default_permissions` values are copied from the live HR master into the preview catalog and covered by contract tests. These are defaults, not effective access grants. Effective authorization still requires the intersection of:
1. Authenticated identity and current session.
2. Active tenant membership and its role/permissions.
3. Active branch assignment and its `job_position_id`.
4. Requested action and server-side policy.
5. Tenant ownership of the target row and branch-to-tenant relationship.

A preview selection never simulates or grants these conditions. It changes only visible navigation.

## RLS observation
The Staging `pg_policies` snapshot shows direct-client deny policies for:
- `public.job_positions`: restrictive deny for `anon` and `authenticated`.
- `public.branch_assignments`: restrictive deny for `anon` and `authenticated`.
- `public.tenant_memberships`: deny for `anon` and `authenticated`.
- `public.branches`, `public.pos_sales`, `public.finance_journal_entries`, `public.branch_inventory`, `public.inventory_items`, `public.inventory_stock_ledger`, `public.stock_movements`, `public.stock_transfers`, and related stock/Finished Goods tables: direct-client deny policies for `anon`/`authenticated`.
- `public.orders`: `service_role_only` policy; no direct authenticated/anonymous row access policy was present in the inspected policy snapshot.

These findings are policy metadata inspection, not a substitute for executing authenticated positive/negative tenant-A/B probes.

Keep these boundaries. Do not expose these tables to the browser to populate the preview selector. The preview catalog is a checked-in static snapshot, not a client-side Data API read.

## Workspace preview coverage
The ERP shell now has synthetic, non-operational content fixtures for dashboard, order/fulfilment, production/KDS, POS, inventory, procurement, finance, branch operations, reports, CRM, HR, delivery, franchise, BI, pricing, catalog, reseller orders, SaaS tenant management, executive command center, and PO approval.

Position-to-workspace routes are explicit in the preview catalog. Owner sees the broad preview set; specialist positions see a constrained workspace subset. All metrics and rows are synthetic labels/data; no actual customer, employee, branch, order, payment, stock, or finance record is read.

## Known authorization gaps / next gates
- Branch Manager's job description includes branch opening/closing, stock adjustments, expense limits, and cash reconciliation, while its current default permission array omits explicit `branches` and `finance` scopes. Map these to action-level permissions before Auth.
- Shift Leader's cash handover/shift responsibilities need explicit shift-close and cash-handover actions; `pos`/`reports` alone are not a complete action matrix.
- Customer Service can request refunds, but the current `orders`/`reports` defaults do not define refund approval authority.
- Finance Admin and Finance Controller require explicit maker-checker/approval boundaries; broad `finance` is not sufficient to express SoD.
- Internal Auditor needs explicit read-only action enforcement, not only `audit`/`reports` labels.
- The 17 `default_permissions` arrays are not a complete action-level permission matrix. They do not encode approve vs create vs read vs reconcile, SoD, limits, or per-tenant/branch scope.
- Membership roles and position codes are separate dimensions; do not equate `tenant_memberships.role` with `job_positions.code`.
- Area Manager and Head of Operations need explicit assigned-region/branch scope; Head Office flags are not an automatic global data grant.
- Owner's preview navigation is not a production global access grant.
- Need a role × position × tenant membership × active branch assignment × action matrix, including negative tenant-A/B tests, before Auth activation.
- Need P01–P09 and authenticated E6 transaction + ledger reconciliation after Auth integration. No release gate is changed by this preview work.

## Safety
`ERP_PREVIEW_ONLY=true`; no Supabase client is initialized in the page, no Auth session is read, operational API helper rejects requests, and all operational controls are disabled. No migration, seed, Auth metadata update, or business mutation was performed.


## Action-level matrix draft
A separate proposed action-level matrix covering all 17 canonical positions, data scope, permitted actions, explicit restrictions, maker-checker controls, and pre-Auth acceptance gates is maintained in [ERP_ACTION_PERMISSION_MATRIX_DRAFT.md](./ERP_ACTION_PERMISSION_MATRIX_DRAFT.md). It is deliberately marked as a design proposal, not an authorization policy. No database permissions, RLS, or HR defaults are changed by that document.


## Latest scope/action recheck — 2026-12-20

A second read-only join of active memberships, active branch assignments, canonical HR positions, branches, and tenant regions confirms:
- Branch Manager and Cashier have active assignments at `STAGING-OPS-01` under the same tenant.
- Finance Controller has an active assignment at `DLC-HQ` under that tenant.
- Two active `tenant_owner` memberships have wildcard permission arrays but no branch assignment. These must not be interpreted as Platform Owner authority or a reason to bypass a separate platform entitlement.
- All three active branch assignments currently have `region_id IS NULL`; there is no active region-linked assignment evidence for Area Manager scope.
- Finance Controller's current membership has `finance`, `reports`, and `audit`; this combination needs an explicit decision on segregation of duties, especially who can independently audit work they approved or posted.

The Staging RLS catalog was re-read. `anon` and `authenticated` have explicit false/false direct-client deny policies on `job_positions`, `branch_assignments`, `tenant_memberships`, `branches`, `pos_sales`, `finance_journal_entries`, `inventory_stock_ledger`, and `stock_transfers`. `orders` is protected by a `service_role_only` policy in the inspected snapshot. This verifies the direct-client boundary only; it does not prove every service-role Edge Function/RPC checks the originating user's identity, membership, branch, action, and maker-checker constraints.

See [ERP_ACTION_PERMISSION_MATRIX_DRAFT.md](./ERP_ACTION_PERMISSION_MATRIX_DRAFT.md) for the detailed 17-position duty/default-permission reconciliation and concrete blockers. No data, schema, RLS, or Auth mutation was performed.

## Server-side authorization code review — 2026-12-20

Read-only inspection of `supabase/functions/dlice-orders/index.ts` and `tenant-permissions.ts` confirms several fail-closed safeguards: bearer token validation via Auth `getUser`, active profile requirement, Platform Owner dual/triple-source identity check (profile role + server allowlist + `app_metadata.platform_owner`), active membership permission intersection, and a closed allowlist for tenant-scoped acceptance actions while global tenant release remains disabled.

This review also found unresolved code-level gaps:
- Coarse permission sets are intersected across all active memberships rather than resolved for an explicit tenant context.
- The inspected `branchAccess` helper applies `starts_on <= today` and `(ends_on IS NULL OR ends_on >= today)` together with `employment_status = active`. Date validity is **not** a current gap in this helper; retain regression coverage.
- The action map does not distinguish read/create/approve/post/reconcile, thresholds, or maker-checker.
- Finance HQ checks use broad finance membership permission plus Head Office/default-permission metadata; this does not prove Finance Controller SoD.
- Some handler gates do not consistently bind the current HR position to the requested action.
- Tenant Owner/Admin branch-wide scope is tenant-limited in the helper, but the two active wildcard tenant_owner memberships require negative cross-tenant proof.
- Source inspection does not replace per-handler review and negative tenant-A/B, wrong-position, expired-assignment and maker-checker tests.

Detailed evidence and remediation gates are in [ERP_ACTION_PERMISSION_MATRIX_DRAFT.md](./ERP_ACTION_PERMISSION_MATRIX_DRAFT.md). These are blockers to enabling the affected actions, not reasons to expose live APIs in preview. Auth remains deferred and the release gates remain closed. No source authorization logic, RLS, schema, or Staging/Production data was changed by this review.


## Read-only Staging recheck — 2026-12-20 (after PR #226/#227 integration)

A fresh aggregate query against project `higoadrzxnhzbbwhdbmh` returned:

- Canonical job positions: **17 total / 17 active**.
- HR employee records: **2 total / 2 active**.
- Active employee records joined to an active canonical position: **2**.
- Active employee records joined to an active tenant membership: **2**.
- Active employee records joined to a matching active branch assignment (same user, position, and tenant): **2**.
- Branch assignments: **42 total / 3 currently active**.
- All **3** currently active branch assignments join to an active tenant membership for the same user and branch tenant.

This is a narrow aggregate reconciliation, not proof that all 17 positions have assigned employees. Fifteen positions remain without a matching active employee record in this snapshot. No employee names, user identifiers, or personal data are copied into this review. No HR, membership, assignment, Auth, or business records were modified.
