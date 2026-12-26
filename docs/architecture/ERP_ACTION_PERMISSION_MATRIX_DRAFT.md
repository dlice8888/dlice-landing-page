# ERP Action-Level Permission Matrix — Draft for Owner Review

Status: **DESIGN DRAFT — NOT AN AUTHORIZATION POLICY**  
Date: 2026-12-20  
Branch: refactor/separate-erp-login-20261220

This document translates the 17 canonical HR positions into proposed action boundaries. It is a design review artifact only. It does not grant access, change default_permissions, modify RLS, or authorize live operations. Auth remains deferred.

## Enforcement model required before Auth

An action is allowed only when every condition is true:

1. Authenticated user and valid current session.
2. Active tenant membership for the requested tenant.
3. Active branch assignment for the requested branch, when the action is branch-scoped.
4. Assigned job position is active and belongs to the assignment.
5. Membership role, position, and action grant are mutually compatible.
6. The target row belongs to the same tenant; branch rows must resolve to that tenant.
7. Action-specific limits, approval state, and segregation-of-duties checks pass.

Effective access must be the **intersection**, never the union, of membership role, position grants, tenant scope, branch/region assignment, and action policy. job_positions.default_permissions are coarse defaults only. tenant_memberships.role must not be treated as a synonym for job_positions.code.

## Proposed position matrix

| Canonical HR position | Proposed data scope | Proposed permitted actions | Explicit restrictions / separation |
|---|---|---|---|
| Branch Manager | Assigned branch only | Read branch orders, POS totals, inventory and staff schedule; manage branch checklist; initiate stock adjustments and expenses within policy limits; submit shift/cash reconciliation | Cannot approve own adjustment/expense; no cross-tenant or unassigned-branch access; no journal editing |
| Shift Leader | Assigned branch + active shift | View shift orders/KDS; assign station work; record handover; submit shift close and cash count; record quality/SOP checks | Shift close and cash variance require a separate approver above configured threshold; cannot alter posted payments or journals |
| Customer Service | Orders and customer records within assigned tenant/channel | Read order/payment status; create complaint and refund request; add customer-service notes; escalate delivery issues | Refund request is not refund approval; no payment capture, settlement, price override, or customer export by default |
| Finance Admin | Tenant finance workspace; branch set explicitly assigned | Prepare expense evidence, draft journals, import statements, match settlement items, prepare reconciliation | Maker only: cannot approve/post/reconcile own prepared record; no user/role administration |
| Finance Controller | Tenant finance scope, with branch visibility defined by membership/assignment | Review and approve eligible journals/settlements; reconcile payment, bank, cash and ledger; close finance period | Cannot approve own prepared item; cannot bypass source/tenant validation; high-risk adjustments require second approval |
| Delivery Coordinator | Assigned branch and assigned delivery jobs | Assign courier, update dispatch state, attach proof of delivery, record failed delivery and exception | No price override, refund approval, payment/settlement mutation, or access to unrelated customer records |
| Internal Auditor | Read-only tenant scope; branch scope explicitly assigned or formally granted | Read audit trail, transaction and ledger evidence, stock movement, approval history; export approved audit evidence | No create/update/delete/approve/void actions; no self-assigned scope; audit access itself must be logged |
| Marketing & CRM | Tenant-scoped campaign data; customer attributes minimized | Draft campaigns, manage permitted catalog content, view aggregated funnel/loyalty metrics, create campaign reports | No raw finance/payroll access; no unrestricted customer export; no price publication without Pricing approval |
| Owner / Direktur | Tenant-wide oversight for the tenant(s) explicitly owned | Read company/branch KPIs; propose and approve pricing, budgets, policies, and designated high-impact actions; manage tenant-level configuration | Owner position alone is not Platform Owner. Cross-tenant platform access requires separate trusted platform entitlement. Maker-checker still applies to self-prepared financial records |
| Area Manager | Assigned region and its branch IDs only | Read regional KPIs; review branch exceptions; initiate operational action plans; approve defined branch operational exceptions | Region-to-branch mapping must be explicit and time-bound; no other region/tenant; no finance journal posting |
| Head of Operations | Tenant-wide operations or explicitly assigned branch set | Read operational performance; manage SOP, capacity and escalation; approve designated operational exceptions; review branch readiness | Head Office flag is not global scope; no finance posting, payroll approval, or unrestricted tenant administration |
| HR / People Operations | Tenant employee directory and assigned branch workforce | Manage employee lifecycle, onboarding, job-position assignment requests, training, schedule and performance records | Cannot approve own onboarding/payroll; sensitive compensation data requires separate HR/payroll grant; cannot grant platform-owner entitlement |
| Kitchen / Production Crew | Assigned branch + active production shift/station | Read assigned KDS tickets and execution instructions; update task status; record output, waste and quality checks | No recipe/BOM cost or confidential R&D formula access; no stock adjustment approval, procurement, or sales/payment actions |
| Kitchen / Production Lead | Assigned branch + production area | Plan batches, prioritize KDS, record production output/waste, review operational recipe instructions and quality | Confidential R&D BOM/costing remains Owner/R&D restricted; no procurement approval, finance posting, or stock adjustment approval |
| Cashier / POS | Assigned branch + active cashier shift | Create POS sale, record approved tender, issue receipt, view own shift totals, submit cash count and shift-close request | No arbitrary price override, refund approval, journal edit, stock adjustment, or access to another branch; refunds require separate approval |
| Inventory Controller | Assigned branch/warehouse and stock buckets | Receive approved goods, record bin movement, count stock, submit opname/variance and transfer requests | Cannot approve own stock adjustment/transfer; sales consume Finished Goods only; no raw-material consumption by POS |
| Procurement / Purchasing | Tenant procurement scope plus explicitly assigned vendors/branches | Create requisitions, compare supplier quotes, draft PO, track delivery, attach vendor documents | Cannot approve own PO above policy threshold, receive/verify own purchase alone, or execute supplier payment; vendor/branch scope explicit |

## Cross-cutting action controls

| Action family | Required control |
|---|---|
| Read | Tenant ownership + branch/region assignment + field-level sensitivity |
| Create / draft | Position grant + scope; record actor and source |
| Update | Same scope as read plus immutable audit event; deny changes to posted/closed records |
| Approve | Separate grant and eligible approver; maker must differ from checker |
| Post / settle / reconcile | Source validation, idempotency, tenant attribution, period and balance checks |
| Refund / void / price override | Separate action grant, reason, threshold, approval, and immutable event |
| Stock adjustment / transfer | Source/destination branch scope, approval state, ledger event and reconciliation |
| HR lifecycle / role assignment | HR authority plus tenant scope; privileged grants require separate trusted workflow |
| Audit / export | Read-only scope, minimized fields, export reason and audit log |

## Known conflicts to resolve before Auth

1. Branch Manager job description includes branch open/close, stock adjustments, expense limits and cash reconciliation, but canonical defaults omit explicit branches and finance scopes.
2. Shift Leader cash handover and shift-close actions are not represented by the current coarse pos/reports defaults.
3. Customer Service refund-request duties must not be conflated with refund approval.
4. Finance Admin and Finance Controller need explicit maker-checker separation.
5. Internal Auditor must be enforced read-only at action/API/RLS level, not just by hiding buttons.
6. Area Manager requires a maintained region-to-branch mapping; Head of Operations requires explicit tenant/branch scope.
7. Owner / Direktur is a tenant business position, not a synonym for the trusted Platform Owner entitlement.
8. Kitchen positions must not expose confidential Owner/R&D BOM or costing.
9. Inventory and Procurement need receive/approve/adjust separation and Finished Goods-only POS consumption.
10. A job-position preview or hidden navigation item must never be treated as authorization.

## Required technical acceptance before enabling Auth

- Resolve the owner-approved action matrix and thresholds.
- Implement server-side authorization for every write RPC/Edge Function; do not trust browser permissions.
- Enforce tenant and branch ownership in every read/write path and RLS policy.
- Add negative tests for cross-tenant, unassigned branch, inactive membership/assignment, revoked session, wrong position, wrong role, maker-checker conflict, and read-only auditor writes.
- Prove P01–P09 execute and PASS on the synchronized exact HEAD.
- Complete authenticated E2E transactions and reconcile POS, payment, settlement, journal, stock, production, outbox, and shift ledgers (E6).
- Keep operational release gates closed until all acceptance evidence is complete.

## Decision boundary

This matrix is intentionally a **proposal**. Do not silently change canonical HR defaults, membership roles, database policies, or production authorization to match it. Owner approval and technical implementation/replay are separate gates.

## Staging evidence reconciliation (read-only, 2026-12-20)

The following facts were rechecked against the current Staging database after this proposal was written. They are evidence about current fixtures and metadata, not authorization acceptance.

### Canonical HR defaults vs job duties

| Position | Canonical `default_permissions` | Gap exposed by job description |
|---|---|---|
| Branch Manager | orders, catalog, inventory, procurement, pos, reports, staff | Opening/closing, expense and stock approval, complaints and cash reconciliation need explicit action grants and limits. |
| Shift Leader | orders, inventory, pos, reports | Cash handover, shift close, production readiness and quality checks need distinct actions. |
| Customer Service | orders, reports | Refund request is a workflow action; refund approval is not granted by this default. |
| Finance Admin | finance, reports | Draft/prepare only; no self-approval or posting of own work. |
| Finance Controller | finance, reports, audit | Reconcile/review/approve only under explicit maker-checker; broad finance scope is not blanket posting authority. |
| Delivery Coordinator | orders, reports | Delivery dispatch/proof/exception only; no payment, settlement or refund action. |
| Internal Auditor | audit, reports | Strict read-only must be enforced on every server command/RPC and database path. |
| Marketing & CRM | reports, catalog | Campaign/customer scope only; no sensitive finance or unrestricted customer export. |
| Owner / Direktur | branches, staff, settings, reports, finance, orders, catalog, inventory, procurement, pos, audit, hr | Tenant business-owner scope; not Platform Owner. Financial SoD still applies. |
| Area Manager | reports, orders, inventory, pos | Assigned-region scope is not currently evidenced by active region-linked assignments. |
| Head of Operations | branches, reports, orders, inventory, procurement, pos, audit | Job description spans 150 branches, but `is_head_office=true` is not a tenant/region/branch grant. |
| HR / People Operations | hr, staff, reports | Employee lifecycle and assignment requests only; no self-payroll approval or platform-owner grant. |
| Kitchen / Production Crew | orders, inventory | Assigned station/shift execution, output, waste and safety checks; no confidential BOM/costing. |
| Kitchen / Production Lead | orders, inventory, reports | Batch planning and operational recipe instruction; no Owner/R&D confidential BOM or costing. |
| Cashier / POS | pos | POS sale, approved tender, receipt, own-shift cash count and close request; no arbitrary override/refund approval. |
| Inventory Controller | inventory, reports | Receive/count/move/submit variance; own adjustment/transfer approval must be separate. |
| Procurement / Purchasing | procurement, inventory, reports | Vendor/requisition/PO/receiving work; no self-approval, independent receiving verification, or supplier payment. |

### Current active Staging membership and branch scope

Read-only joins of active tenant memberships, active branch assignments, job positions and branch/region records returned:
- One active Branch Manager assignment, role `branch_manager`, branch `STAGING-OPS-01`, tenant `00000000-0000-4000-8000-000000000001`.
- One active Cashier assignment, role `cashier`, same branch and tenant.
- One active Finance Controller assignment, role `finance`, HQ branch `DLC-HQ`, same tenant.
- Two additional active `tenant_owner` memberships with wildcard permission arrays but no branch assignment in this join. Their wildcard membership permission is not proof of a Platform Owner entitlement and must not be used to bypass a separate trusted owner boundary.
- All three active branch assignments match an active membership for the branch tenant and the canonical position defaults. This is a limited positive data-integrity check, not a permission or RLS probe.
- All three active assigned branches currently have `region_id IS NULL`; the joined `tenant_regions` values are therefore absent. Regional access for Area Manager cannot be enabled from current assignment evidence. Do not infer region membership from `is_head_office`, city, or branch naming.

### RLS and API enforcement observations

The current Staging policy catalog returned explicit `deny_direct_client_access` policies (`USING false`, `WITH CHECK false`) for `anon` and `authenticated` on:
- `job_positions`, `branch_assignments`, `tenant_memberships`, `branches`
- `pos_sales`, `finance_journal_entries`, `inventory_stock_ledger`, `stock_transfers`

The `orders` table had a `service_role_only` policy in the inspected snapshot. This preserves the no-direct-client-access boundary for the inspected objects. It does not prove the service-role Edge Functions/RPCs enforce per-user tenant/branch/action authorization; every server entry point must be audited separately before Auth.

### Concrete pre-Auth blockers

1. No active region-linked assignment exists in the checked active sample; Area Manager region-to-branch access remains unproven.
2. Head Office flag is descriptive metadata only; explicit tenant/branch scope must be sourced from membership and assignment records.
3. Two active tenant-owner memberships have `permissions=["*"]`; prove they cannot confer platform-wide authority or bypass position/action policy.
4. Active Finance Controller has both `finance` and `audit`; define whether that combination is allowed for a single identity and separate preparation, approval, posting, and audit of own actions.
5. Confirm every service-role-only server path independently validates caller identity, active membership, assigned branch, target tenant, position/action grant, and SoD before performing a write.
6. Negative tenant-A/B and unassigned-branch probes remain mandatory; current metadata joins do not replace P01–P09.

No Staging records, Auth identities, RLS policies, migrations, or Production objects were changed during this recheck.

## Server authorization source review — dlice-orders

Read-only source inspection of `supabase/functions/dlice-orders/index.ts` and `tenant-permissions.ts` on this branch adds the following implementation facts. These are source-level findings, not runtime security acceptance.

### Existing safeguards observed

- The Edge Function validates the bearer token with `authClient.auth.getUser(token)`, then requires an active `admin_profiles` row.
- Global Platform Owner identity is not derived from the HR Owner position: the helper requires active profile, `profile.role === "owner"`, explicit server-side user-ID allowlist, and `app_metadata.platform_owner === true`.
- Non-platform users derive coarse permissions from active tenant memberships. The current helper intersects permission sets across all active memberships; a wildcard is neutral when intersecting a narrower membership.
- Tenant-sensitive admin/ERP actions are fail-closed unless explicitly listed as tenant-scoped acceptance actions. Global release flags remain false.
- The branch authorization helper resolves the branch tenant, checks an active membership in that tenant, then grants tenant-wide branch access only to `tenant_owner` / `tenant_admin`; other members need a branch assignment.
- Direct browser access to inspected operational tables remains denied by Staging RLS; the Edge Function uses server-side service credentials after authenticating the caller.

### Gaps requiring code-level closure before enabling the corresponding action

1. `resolveTenantScopedPermissions` intersects all active memberships globally, not per selected tenant. This is conservative for permission breadth but is not a substitute for resolving an explicit tenant context per request.
2. The inspected `branchAccess` helper in current `dlice-orders/index.ts` applies `starts_on <= today` and `(ends_on IS NULL OR ends_on >= today)` alongside `employment_status = active`. Date validity is **not** a current gap in this helper; preserve these predicates with regression tests.
3. The current action permission map is coarse (e.g. one `finance` or `inventory` permission can cover multiple action names). It does not encode create vs approve vs post vs reconcile, thresholds, maker/checker, or read-only audit.
4. `hasFinanceHQ` combines the coarse membership finance permission with `is_head_office` and HR `default_permissions`; this does not establish action-specific Finance Controller authority or SoD.
5. `tenant_owner` / `tenant_admin` role grants tenant-wide branch enumeration/access within the membership tenant. This is distinct from Platform Owner, but the two active wildcard `tenant_owner` memberships still require explicit confirmation that no route treats them as cross-tenant/global.
6. Position code is not consistently part of the request-time action predicate. A valid tenant role plus broad permission can pass a coarse gate without proving the user's current active branch assignment carries the required canonical position.
7. The `erp-list-assignments` route is self-only for non-owners, but its `isOwner` exception is Platform Owner rather than tenant Owner. HR/tenant assignment administration therefore needs a separately scoped authorization design.
8. Source inspection alone cannot certify every branch/tenant query or database RPC. Each allowlisted acceptance action and every proposed write action needs a per-handler review plus negative tests for wrong tenant, unassigned branch, inactive/expired assignment, wrong position, wrong action, and maker/checker conflict.

**Decision:** keep Auth integration and operational access deferred. Do not add additional actions to the tenant-scoped allowlist or broaden coarse permissions to make preview navigation work. Preview navigation is static and independent of these server permissions.


## Action decision grid — explicit deny-by-default baseline

This grid decomposes the proposed job duties into action verbs. It is a **target policy specification**, not an enabled grant. A blank/denied cell must remain denied until an owner-approved policy, handler enforcement, and negative tests exist. The preview dropdown does not evaluate this grid.

| Position | Read | Create / submit | Update | Approve | Post / settle | Reconcile | Mandatory scope |
|---|---|---|---|---|---|---|---|
| Branch Manager | Assigned branch operations | Checklist, expense/stock request, shift close request | Draft branch records | Only separately delegated operational items; never own request | Deny finance posting | Submit branch cash/stock reconciliation; independent checker required | One active assigned branch |
| Shift Leader | Assigned shift orders/KDS/POS | Handover, cash count, quality check | Own open-shift tasks | Deny own shift close/variance | Deny | Submit shift close; independent approver for variance | Assigned branch + active shift |
| Customer Service | Tenant-authorized order/customer subset | Complaint, service note, refund request | Own open service case | Deny refund approval | Deny capture/settlement | Deny finance reconciliation | Tenant + assigned channel/case |
| Finance Admin | Explicitly assigned finance records | Draft journal, expense evidence, statement import, match proposal | Own unposted drafts only | Deny | Deny own posting/settlement | Prepare reconciliation only; cannot certify own work | Tenant + explicitly assigned branch set |
| Finance Controller | Authorized finance records and evidence | Exception/reconciliation proposal | Unposted records within assigned workflow | Eligible independent items only; never own maker record | Only explicit post/settle grant after approval | Eligible ledger/bank/cash reconciliation; exclude own maker chain | Tenant + explicitly assigned finance scope; HQ is not global |
| Delivery Coordinator | Assigned delivery jobs | Dispatch assignment, POD, exception | Own open delivery state | Deny refunds/payment changes | Deny | Delivery exception reconciliation only | Assigned branch + assigned delivery job |
| Internal Auditor | Audit-approved tenant/branch evidence | Deny business mutations; audit export request only | Deny | Deny | Deny | Read/verify only; cannot write reconciliation result | Explicit audit scope; read-only |
| Marketing & CRM | Minimized tenant campaign/customer data | Draft campaign/content | Own draft campaign | Deny price publication approval | Deny | Aggregated campaign metrics only | Tenant + campaign/customer purpose |
| Owner / Direktur | Tenant(s) explicitly owned | Policy/pricing/budget proposals | Draft tenant configuration | Designated high-impact approvals with SoD | No blanket finance posting; explicit separate grant required | Oversight/read review; not self-certification | Explicit tenant ownership; never inferred as Platform Owner |
| Area Manager | Assigned region/branch metrics | Regional action plan | Own draft plan | Only delegated operational exception | Deny | Regional operational review only | Explicit, active region-to-branch mapping; currently unproven |
| Head of Operations | Explicit tenant/branch operational data | SOP/capacity/escalation proposals | Own operational drafts | Delegated operational exceptions only | Deny finance posting | Operational review only | Explicit tenant + assigned branch set; Head Office flag alone is insufficient |
| HR / People Operations | Tenant employee/workforce fields by sensitivity | Onboarding/assignment/schedule requests | Permitted employee lifecycle fields | Independent onboarding/assignment approval only; no self-approval | Deny payroll posting unless separate grant | HR process review, not finance certification | Tenant + assigned workforce/branch scope |
| Kitchen / Production Crew | Assigned station tickets and operational instructions | Output/waste/QC records | Own open production task | Deny | Deny | Production count submission only | Assigned branch + shift + station |
| Kitchen / Production Lead | Assigned production and operational recipe data | Batch plan/output/QC | Own open production plans | Production release only if independent and separately granted | Deny finance posting | Production output/waste reconciliation submission | Assigned branch + production area; confidential R&D BOM excluded |
| Cashier / POS | Own shift and authorized branch catalog | POS sale/tender/receipt/cash count | Own open cart/shift only | Deny refund/price override approval | Capture only through approved payment flow; no journal posting | Submit own shift close; independent review | Assigned branch + active cashier shift |
| Inventory Controller | Assigned warehouse/bin/stock bucket | Receipt, movement, count, transfer/adjustment request | Draft/unposted movement only | Deny own adjustment/transfer approval | Deny finance posting | Submit stock variance; independent checker | Assigned branch/warehouse + permitted stock bucket |
| Procurement / Purchasing | Assigned vendors, requisitions, PO and receiving status | Requisition, quote, draft PO, receiving evidence | Own draft procurement records | Deny own PO approval and own receiving verification | Deny supplier payment | Submit three-way match; independent finance approval | Tenant + explicit vendor/branch assignment |

### Mandatory deny rules (apply to every position)

- No active membership for the requested tenant → deny.
- Membership tenant differs from target row tenant → deny.
- Branch does not belong to requested tenant → deny.
- Branch-scoped action without a current active assignment for that branch → deny, except a separately verified tenant-owner/admin branch-wide policy limited to that same tenant.
- Assignment not yet effective, expired, inactive, or attached to a different job_position_id → deny.
- Membership role, canonical active position, and action grant are incompatible → deny; never infer one dimension from another.
- default_permissions is not an action grant. A preview fixture or visible navigation item is never an authorization credential.
- tenant_owner, tenant_admin, wildcard permission, or HR Owner position does not imply Platform Owner. Platform Owner remains a separate trusted identity predicate.
- Area/region access without explicit active region-to-branch mapping → deny. is_head_office does not create a global or regional scope.
- Internal Auditor write/approve/post actions → deny. Finance maker approving/posting/reconciling own source chain → deny.
- Cashier refund approval, arbitrary price override, inventory adjustment approval, procurement self-approval, and Kitchen access to confidential R&D BOM/costing → deny unless a separate, approved policy explicitly defines otherwise.
- A service-role Edge Function/RPC must still authorize the originating user; service credentials do not confer user authority.

### Minimum per-handler negative test matrix

Every allowlisted or newly enabled handler must prove all applicable cases against both read and mutation paths:

| Probe | Expected result |
|---|---|
| Active user, matching tenant, matching active branch/position/action | Allow only the explicitly approved action |
| Tenant A identity targeting Tenant B row | Deny; no read leakage or mutation |
| Active membership but unassigned branch | Deny |
| Branch belongs to another tenant | Deny |
| Revoked/inactive membership | Deny |
| Assignment starts in future or ended before current business date | Deny |
| Assignment position differs from required position | Deny |
| Correct coarse permission but wrong action verb (read vs approve/post/reconcile) | Deny |
| Maker attempts own approval, posting, or independent reconciliation | Deny |
| Internal Auditor attempts create/update/approve/post | Deny |
| Tenant Owner wildcard attempts cross-tenant or Platform Owner-only action | Deny |
| Area Manager without explicit active region mapping | Deny |
| Missing/invalid/revoked bearer session | Deny before data access |
| Retry of a financial/stock mutation with same idempotency key | No duplicate ledger effect |

No production permission, RLS, Auth, migration, or Staging record is changed by this specification.
