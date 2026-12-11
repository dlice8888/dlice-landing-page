# Controlled migration port reconciliation — 2026-12-11

## Frozen baseline
- Repository: `dlice8888/dlice-landing-page`
- Target baseline: `6abb78ef2a6dc88a01280eabead9db81ad66bc66`
- Supabase staging project: `higoadrzxnhzbbwhdbmh`
- Applied migration count at inspection: 135; source versions: 135; exact version-set match: 135/135.
- Policy: no direct staging mutation, no history edits, no replay of already-applied migrations.

## Candidate classification
- PR #215: versions 20261204171235, 20261204173137, 20261204194610 are already present in staging source and applied history. Do not port/reapply. Versions 20261205120000 and 20261205130000 are new source candidates.
- PR #216: version 20261205100000 is a new source candidate. It must be tested with #215's later historical-cash hardening candidates and reviewed for separation-of-duties, allowlist and period-open invariants.
- PR #225: version 20261205151704 is byte-for-byte identical to already-applied staging migration `20261206063012_procurement_po_approval.sql`; it is deliberately excluded to avoid duplicate constraint creation. Versions 20261205165400, 20261205173000 and 20261205174500 are new source candidates and remain an ordered invoice/AP/payment chain.
- PR #181: excluded from this port. It changes historical migration files and contains a mixed set of already-applied, renamed/superseded, and new versions. Resolve each source/provenance dependency separately; never replace a migration whose version is already applied.

## Ported candidate sequence
1. 20261205100000 — historical Cash Finance approval gate (#216)
2. 20261205120000 — historical Cash source-evidence hardening (#215)
3. 20261205130000 — revoke future broad client default privileges (#215)
4. 20261205165400 — supplier invoice intake (#225)
5. 20261205173000 — supplier three-way AP (#225)
6. 20261205174500 — supplier payment settlement (#225)

## Acceptance gates before staging merge
- Disposable full migration replay from the frozen baseline.
- Exact-head quality and feature acceptance checks.
- SQL privilege/RLS and tenant-boundary tests.
- Procurement workflow positive E2E, with no supplier payment/settlement mutation against production.
- Historical Cash remains blocked from posting until separately approved Finance Controller authorization and open-period evidence are verified.
- Staging migration application must use the approved repository workflow only; do not manually edit schema_migrations or execute migrations ad hoc.

This PR is a controlled source port for CI/replay review only. It is not authorization to apply migrations to staging or post historical transactions.
