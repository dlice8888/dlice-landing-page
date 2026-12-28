# 18-domain PR consolidation status — 2026-12-29

## Snapshot

Repository: `dlice8888/dlice-landing-page`  
Staging head at snapshot: `da41365c3b64054274c45ac601d002ef91d6fcca`

GitHub returned exactly three open PRs at this checkpoint:

| PR | Role | Head | Base | Status | Current compare to Staging |
|---:|---|---|---|---|---|
| #532 | Staging → main promotion envelope | `staging` | `main` | open, non-draft | 2,077 commits / 1,177 files in previously verified envelope; do not merge wholesale |
| #535 | Domain 07 — Procurement & Supplier | `fix/domain07-settlement-amount-digits-20261228` | `staging` | draft | 5 ahead / 84 behind; 5 changed files |
| #537 | Domain 17 — Integrations & Automation | `feat/domain-17-integrations-automation-20261227` | `staging` | draft | 22 ahead / 107 behind; 18 changed files |

Target is 18 domain PRs. Current state is 2 domain PRs plus 1 promotion envelope; therefore 16 domain PRs are still absent. Do not count #532 as a domain PR.

## Exact-head evidence and blockers

### PR #535 — Domain 07

- Current head: `d22b0b800bdf9bc444adbd8360fecb7e29d56458`.
- Compare: 5 commits ahead / 84 behind; 5 changed files.
- Current diff covers verified supplier settlement evidence, byte amount parsing, evidence metadata non-null checks, and related tests.
- Run #52365898715: static checks PASS; procurement-specific acceptance, disposable migration replay, P01-P15, browser/CORS, public P0 and authenticated E6 were SKIPPED.
- Vercel deployment failed due `api-deployments-free-per-day` (>100 deployments/day).
- Migration `20261228120000` remains one of five pending hosted migrations.
- Keep draft; rebase to current Staging and run focused replay/tests before merge.

### PR #537 — Domain 17

- Current head: `c2c9667c974774a4e5ab02aa7a86967e7bb9ba70`.
- Compare: 22 commits ahead / 107 behind; 18 changed files.
- Diff includes Midtrans webhook/provider contracts, Xendit payroll payout adapter and test contracts; Finance clearing SQL remains docs-only draft.
- Run #52077639007: static checks PASS only; all domain runtime, migration replay, P01-P15, browser/CORS and authenticated E6 jobs were SKIPPED.
- Vercel deployment failed due `api-deployments-free-per-day`.
- Keep draft; rebase and run exact-head provider tests; do not enable provider network/payouts or promote docs-only SQL into migrations without approval.

### PR #532 — promotion envelope

- Staging → main is not a domain implementation PR.
- It remains a broad promotion envelope; do not merge until the 18 domain PR set, migration provenance, exact-head CI and production boundary are independently reconciled.

## Required next actions

1. Create/reconcile domain PRs 01–06, 08–16, and 18 from reviewed canonical implementation heads; Domain 07 and 17 are represented by drafts #535 and #537 but not accepted.
2. For every domain PR, record unique files, migrations, SQL tests, runtime tests, dependencies, base/head SHA and exact-head CI. Do not create empty PR shells just to hit the number 18.
3. Rebase each draft onto current Staging before acceptance; a passing static check on a stale head is not inherited.
4. Keep the single workflow target. No additional workflow YAML is introduced by this consolidation report.
5. Keep production unchanged; hosted migration dry-run/apply and Staging business-data mutation remain separately gated.

## Related audit artifacts

- [Complete branch/PR head inventory](2026-12-29-branch-pr-disposition.json)
- [46 no-PR-head compare audit](2026-12-29-unreferenced-branch-commit-audit.md)
- [Five pending hosted migration source reconciliation](2026-12-29-hosted-migration-source-reconciliation.md)

No PR was merged or closed by this audit. No branch was deleted or force-moved.
