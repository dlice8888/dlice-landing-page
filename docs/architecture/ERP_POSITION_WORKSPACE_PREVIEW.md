# ERP Position Workspace Preview

Date: 23 December 2026  
Environment reviewed: Supabase Staging `higoadrzxnhzbbwhdbmh`

## Surface separation

D’Lice has three top-level surfaces:
1. `index.html` — public Landing Page.
2. `login.html` — separate Login placeholder. Auth activation remains deferred.
3. `erp.html` — one operational ERP shell containing workspaces by jobdesk.

The ERP page no longer embeds a username/password form. If an existing Supabase session is present, the page resolves the current server-side operational profile and uses the existing session without asking the user to log in again. If no session is available, it opens the synthetic preview selector.

## Canonical position catalog

A read-only Staging query on 23 Dec 2026 confirmed 17 active `public.job_positions` records. The static preview metadata mirrors their canonical IDs, codes, titles, departments, descriptions and default-permission metadata. The catalog is checked in as UI fixture metadata; it does not query HR tables from the browser and does not seed or modify HR records.

## Preview behavior

- The selector is displayed beside the ERP brand and groups positions by department.
- Selecting a position changes only the preview navigation and synthetic workspace content.
- Preview profile uses `role: preview`, an empty `permissions` array, and a separate `previewWorkspaces` list.
- `allowedNav` uses that list only while `previewMode` is true.
- `loadActive` returns before operational data loading; the shared `call` helper rejects every API call in preview mode.
- Operational controls are disabled; only navigation and the selector remain interactive.
- The preview catalog is not an authorization credential and does not simulate tenant, branch, role or action authorization.
- When a valid existing session is present, preview mode is hidden and normal server-resolved role/permission behavior remains in effect.

All 21 workspace fixtures contain synthetic metrics and rows. No real customer, employee, branch, order, payment, stock, production or finance data is displayed in preview mode.

## Authorization boundary

The canonical HR `default_permissions` values are display metadata only. Effective operational authorization still requires authenticated identity, active tenant membership, role, active branch assignment and position, action-level server policy, maker-checker controls, and target-row tenant/branch scope. A preview selection never grants these conditions.

`ERP_ACTION_PERMISSION_MATRIX_DRAFT.md` is a design proposal only, not an authorization policy. It must be reviewed and converted into server-side action policy and negative tests before Auth or release gates are expanded.

## Responsive safeguards

The ERP shell constrains page width, keeps the desktop sidebar independently scrollable, wraps the topbar selector on narrow screens, confines horizontal scrolling to tables, and uses responsive breakpoints for tablet and mobile widths. The selector remains keyboard accessible and has a visible focus outline.
