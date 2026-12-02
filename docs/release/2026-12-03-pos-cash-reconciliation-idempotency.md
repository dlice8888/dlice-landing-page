# POS cash reconciliation idempotency and shift-close gate

## Scope

Migration `20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql` hardens the cash reconciliation snapshot used by POS shift close.

- A unique index permits at most one reconciliation snapshot per shift. The migration aborts if pre-existing duplicate shift snapshots are found; it does not delete or rewrite operational rows.
- A database trigger rejects UPDATE and DELETE of reconciliation snapshots.
- `pos_reconcile_cash_drawer_atomic` locks the shift row and returns the existing snapshot for an identical request (including actor, tenant, branch, expected/count/variance amounts, ledger snapshot, and reason). A different replay payload fails with `pos_cash_reconciliation_idempotency_conflict`.
- `pos_close_shift_atomic` requires a matching reconciliation snapshot and rejects missing, stale, or tenant/branch-mismatched snapshots before closing.
- Existing RPC signatures and SECURITY INVOKER posture are preserved.

## Validation status

- Disposable migration replay: the migration applied successfully in the repository's disposable Supabase database. The complete test job did not pass on its first attempt because the new pgTAP file used an unsupported matcher name; that test syntax is being corrected and must be rerun.
- Behavioral pgTAP and two-session concurrency coverage are still required. Catalog/function-definition assertions are not runtime proof of duplicate replay, changed-payload rejection, close-gate behavior, or concurrent close serialization.
- Authenticated staging POS E2E has not yet been dispatched. It must be run only against the fixed staging environment with explicit `confirm_staging_mutations=true`.
- No migration has been applied to staging or production as part of this change.

## Rollout sequence

1. Confirm duplicate-snapshot preflight is clean on the target staging database.
2. Apply this migration to staging only through the approved migration workflow.
3. Run authenticated POS E2E and inspect persisted reconciliation, tender, cash movement, shift close, and audit evidence.
4. Keep this PR unmerged and both release flags false until disposable replay, behavioral tests, staging E2E, and reconciliation evidence all pass.
5. Production rollout requires a separate explicit release decision; this document does not authorize it.
