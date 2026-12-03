# POS cash reconciliation idempotency and shift-close gate

## Scope

Migration `20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql` hardens the cash reconciliation snapshot used by POS shift close.

- A unique index permits at most one reconciliation snapshot per shift. The migration aborts if pre-existing duplicate shift snapshots are found; it does not delete or rewrite operational rows.
- A database trigger rejects UPDATE and DELETE of reconciliation snapshots.
- `pos_reconcile_cash_drawer_atomic` locks the shift row and returns the existing snapshot for an identical request (including actor, tenant, branch, expected/count/variance amounts, ledger snapshot, and reason). A different replay payload fails with `pos_cash_reconciliation_idempotency_conflict`.
- `pos_close_shift_atomic` requires a matching reconciliation snapshot and rejects missing, stale, or tenant/branch-mismatched snapshots before closing.
- Existing RPC signatures and SECURITY INVOKER posture are preserved.

## Validation status

- Disposable migration replay on PR #188 head `464296571066d1acdfc17d80c8b18d2e336b18ea`: PASS. All 21 pgTAP files and 1,737 assertions passed.
- Two independent PostgreSQL sessions raced to close one shift in the disposable database: PASS; exactly one close snapshot and one close audit event persisted.
- The current consolidated branch replays the same migrations on top of staging head `e09fc33fe98c6e56da4e1783438264113334f5ac`; this exact-head replay is pending CI. The above is disposable-only evidence, not staging runtime proof.
- Authenticated staging POS E2E has not yet been dispatched. It must be run only against the fixed staging environment with explicit `confirm_staging_mutations=true`.
- No migration has been applied to staging or production as part of this change.

## Rollout sequence

1. Confirm duplicate-snapshot preflight is clean on the target staging database.
2. Apply this migration to staging only through the approved migration workflow.
3. Run authenticated POS E2E and inspect persisted reconciliation, tender, cash movement, shift close, and audit evidence.
4. Keep this PR unmerged and both release flags false until disposable replay, behavioral tests, staging E2E, and reconciliation evidence all pass.
5. Production rollout requires a separate explicit release decision; this document does not authorize it.
