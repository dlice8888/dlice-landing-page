# Omnibus #482 migration candidate disposition — 2026-12-27

These files are preserved verbatim for provenance. They are **not active migrations** and must not be copied into `supabase/migrations` or applied to hosted Staging without a new review.

| Candidate | Disposition | Evidence / reason |
|---|---|---|
| `20261130121102_harden_owner_branch_assignment_json_boolean.sql` | Superseded / provenance review | Live Staging `public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)` already requires `raw_app_meta_data -> 'platform_owner' = 'true'::jsonb`, has empty `search_path`, and is executable only by `service_role` and `postgres`. The candidate duplicates this behavior; the exact source migration that established the live definition must be reconciled before any replay. |
| `20261216005000_staging_machine_session_issuance_audit.sql` | Blocked / no active consumer | No references to `staging_machine_session_issuances` or `github_jti` exist in the active master workflow or P01–P15 runtime. The table has no append-only trigger, grants `service_role` ALL privileges, and cascades Auth user deletion into audit rows. It is not an acceptable audit trail as written. |

Domain 02 migrations `20261129180000`, `20261130121101`, and `20261130121103` remain in PR #452 and are not duplicated here. In particular, `20261130121101` remains blocked until the deployed Midtrans creation endpoint is retired and legacy pending sales are authoritatively reconciled.

No hosted DDL, Auth identity mutation, or migration history repair was performed.
