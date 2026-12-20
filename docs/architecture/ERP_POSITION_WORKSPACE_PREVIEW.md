# ERP Position Workspace Preview

## Architecture
D’Lice has three top-level surfaces: Landing Page, Login Page, and the ERP application. Position/jobdesk workspaces live inside the ERP shell; they are not separate applications.

## Preview catalog
`src/erp-workspace-preview.mjs` provides 17 illustrative position fixtures. The selector in ERP preview changes only the local UI navigation. It does not create a session, load tenant data, grant permissions, or enforce access.

The catalog is intentionally UI metadata. Production authorization must be implemented separately using account identity, tenant membership, active branch assignment, role, position, action permissions, and server-side RLS/API checks.

## Preview safety
- `ERP_PREVIEW_ONLY=true` is the explicit preview switch for this branch.
- The shared ERP API helper rejects calls in preview mode.
- Live session bootstrap is bypassed in preview mode.
- All controls except navigation and the position selector are disabled.
- No tenant data, POS transaction, payment, inventory mutation, or database write is created by preview interaction.

## Position coverage
Tenant Owner; Branch Manager; Assistant Branch Manager; Cashier; Senior Cashier; Kitchen Lead; Kitchen Staff; Production Supervisor; Warehouse Supervisor; Warehouse Staff; Procurement Officer; Finance Controller; Finance Staff; HR Manager; HR Staff; Delivery Coordinator; Franchise Manager.

This is an initial preview taxonomy, not a claim that the existing HR/job-position master has been reconciled. Before Auth activation, map these preview fixtures to canonical job_position IDs and the approved permission matrix.

## Deferred
Supabase Auth login/session, real role and position resolution, tenant/branch scope enforcement, RLS acceptance, authenticated browser tests, and E6 transaction reconciliation remain deferred to the final Auth/acceptance phase.
