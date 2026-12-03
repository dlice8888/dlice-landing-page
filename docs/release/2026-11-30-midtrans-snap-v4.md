# Midtrans Snap v4 redirect persistence

Date: 30 November 2026
PR: #179
Migration: `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql`

## Finding
Midtrans sandbox returned HTTP 201 with a valid token and redirect host `app.sandbox.midtrans.com`, but its redirect path was `/snap/v4/redirection`. The Edge Function had accepted only the legacy `/snap/v2/vtweb/` path, and the database RPC independently rejected the v4 redirect. The provider request was successful; the persistence allowlist was stale.

## Change
- Accept the current Snap v4 sandbox redirect path while retaining the legacy v2 path for compatibility.
- Continue to require HTTPS and the exact sandbox host; no arbitrary redirect host is accepted.
- Keep the atomic intent/sale/tenant/branch/actor checks and provider response hash validation.
- Keep direct execution restricted to `service_role`.

## Validation and rollout
- Added a disposable pgTAP contract for RPC presence, v4 path support, and execute ACL.
- Staging Edge Function `pos-midtrans-payment` v8 accepts the v4 redirect path, but authenticated E6 remains pending until this migration is applied to staging and the E2E is rerun.
- Migration has not yet been applied to shared staging.
- Production remains untouched; tenant release flags remain false.


The pull request is retargeted to `staging` so the exact migration replay and authenticated acceptance gates can validate the full integration branch before any merge or shared-staging migration apply.
