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

## PR #181 source provenance reconciliation
- #181 has 33 migration paths. 21 versions are already present in staging source and applied history; 12 paths are absent under their candidate versions.
- Three legacy paths are byte-for-byte identical to canonical staging migrations under later versions: `20261128102000` → `20261129104739`; `20261128103500` → `20261129104911`; `20261129050000` → `20261129104916`.
- Five more paths are byte-for-byte duplicates of applied canonical versions: `20261130102000` → `20261129171431`; `20261130102500` → `20261129171529`; `20261130103000` → `20261129172109`; `20261130110000` → `20261129172434`; `20261130121000` → `20261129191152`.
- `20261129153600` is byte-for-byte identical to already-applied `20261129163650`.
- `20261130121101` decommissions Midtrans and is incompatible with current staging payment support; exclude it.
- `20261130121102` and `20261130121103` are not to be replayed blindly. The live branch-assignment RPC already enforces a JSON boolean Platform Owner claim, and the live POS cash path already has the later single-preallocated-tender/receipt guard. Their exact source provenance is tracked separately.
- No #181 migration is approved for port as-is.

## POS / Executive dependency stack (#164, #161, #162, #163)
- #164 is 370 commits ahead / 509 behind staging. Its three versions `20261129172425`, `20261129172429`, `20261129172431` duplicate already-applied canonical versions `20261129171431`, `20261129171529`, `20261129172109`.
- #164 `20261129170000_catalog_publication_active_product_guard.sql` is not a standalone migration: current staging lacks the matching Owner catalog Edge handler and ERP approval panel.
- #164 `20261129180000_pos_atomic_receipt_persistence.sql` is excluded because it replaces the current POS order RPC with a cash-only implementation; current staging supports Midtrans and reseller bank_transfer/QRIS.
- #163's `20261128110000_executive_command_center_persistence.sql` is incompatible as-is with existing staging `executive_approval_delegations` and `executive_approval_decisions` schemas. A clean forward schema design is required.
- #162 POS modules expose older contracts than current staging modules; do not replace newer staging implementations with this snapshot.
- #161 split-tender UI is blocked until an atomic server-side multi-tender contract and authenticated POS E6 acceptance exist.
- All four branches remain separate from this migration port; exact-head CI success on their old branch snapshots does not authorize merge.

## Acceptance gates before staging merge
- Disposable full migration replay from the frozen baseline.
- Exact-head quality and feature acceptance checks.
- SQL privilege/RLS and tenant-boundary tests.
- Procurement workflow positive E2E, with no supplier payment/settlement mutation against production.
- Historical Cash remains blocked from posting until separately approved Finance Controller authorization and open-period evidence are verified.
- Staging migration application is prepared in `.github/workflows/staging-apply-approved-migrations.yml`: manual dispatch only, exact staging project/ref, explicit confirmation, exact six-version pending allowlist, `supabase db push --include-all --yes`, and post-apply 141/141 verification. It does not edit `schema_migrations` directly or apply production changes.

This PR is a controlled source port for CI/replay review only. It is not authorization to apply migrations to staging or post historical transactions.
