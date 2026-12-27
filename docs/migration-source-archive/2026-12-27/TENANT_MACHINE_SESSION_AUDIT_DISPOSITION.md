# Tenant machine-session issuance audit disposition

Source candidate: `20261216005000_staging_machine_session_issuance_audit.sql`
Original source SHA: `dab97952c1b1818c64c00b62fb0535b1894b27b8`

**Status: archived / not executable.**

Read-only inspection found no reference to `staging_machine_session_issuances` or `github_jti` in the current master workflow or the current tenant P01–P15 runtime. The candidate table has no append-only trigger, grants `service_role` ALL privileges, and cascades Auth user deletion into audit rows. The current workflow uses existing tenant fixtures and does not require this table.

Do not restore the SQL to `supabase/migrations` until an active consumer is specified, retention and deletion semantics are approved, immutable audit evidence is implemented, and exact-SHA disposable replay passes. No hosted DDL or Auth identity mutation was performed.
