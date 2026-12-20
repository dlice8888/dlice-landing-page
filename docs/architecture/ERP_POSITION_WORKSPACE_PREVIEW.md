# ERP Position Workspace Preview

## Architecture
D’Lice has three top-level surfaces: Landing Page, Login Page, and ERP. All jobdesk workspaces live inside one ERP shell; they are not separate applications.

## Canonical position fixtures
`src/erp-workspace-preview.mjs` now mirrors the 17 active rows in the Staging `public.job_positions` master using canonical IDs, codes, titles, departments, job descriptions, and `default_permissions` as read-only metadata.

The selector uses the canonical HR job positions:
Branch Manager; Shift Leader; Customer Service; Finance Admin; Finance Controller; Delivery Coordinator; Internal Auditor; Marketing & CRM; Owner / Direktur; Area Manager; Head of Operations; HR / People Operations; Kitchen / Production Crew; Kitchen / Production Lead; Cashier / POS; Inventory Controller; Procurement / Purchasing.

The earlier illustrative labels that did not exist in the HR master were removed. No HR master row was created or changed.

## Workspace previews
`src/erp-workspace-preview-content.mjs` provides synthetic fixtures for the ERP's dashboard, orders, production/KDS, POS, inventory, procurement, finance, branches, branch checklists, reports, CRM, HR, delivery, franchise, BI, pricing, catalog, reseller orders, SaaS tenant management, executive command center, and PO approval.

Each of the 17 positions has an explicit preview workspace route list. A selector change updates navigation and content inside the same ERP shell.

## Preview safety
- `ERP_PREVIEW_ONLY=true` is the explicit preview switch for this branch.
- No Supabase client is initialized by the ERP preview page.
- No Auth session is read or created.
- The shared ERP API helper rejects requests in preview mode.
- Operational controls are disabled; only navigation and the position selector remain interactive.
- All displayed metrics and rows are synthetic; no live tenant, employee, branch, order, payment, stock, or finance data is loaded.
- The preview catalog is not an authorization policy and must never be used to grant production access.

## Authorization boundary
Canonical `default_permissions` are metadata defaults, not complete action grants. Production authorization must resolve identity, tenant membership and role, active branch assignment and position, action-level permission, segregation-of-duties constraints, and row tenant/branch scope on the server. Direct-client RLS deny policies on HR position, assignment, and tenant membership tables remain in force.

The preview selector does not simulate this enforcement. See `ERP_POSITION_PERMISSION_REVIEW.md` for the Staging audit snapshot and remaining authorization gates.

## Deferred
Auth login/session, effective role/position resolution, tenant/branch enforcement acceptance, P01–P09, authenticated responsive browser QA, and authenticated E6 transaction plus ledger reconciliation remain deferred until the final Auth/acceptance phase.
