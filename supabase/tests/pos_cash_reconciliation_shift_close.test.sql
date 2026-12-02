begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

select has_column('public','cash_reconciliations','tenant_id','cash reconciliation has tenant scope');
select has_column('public','cash_reconciliations','ledger_snapshot','cash reconciliation has immutable ledger snapshot');
select has_column('public','cash_reconciliations','snapshot_sha256','cash reconciliation has snapshot hash');
select has_column('public','pos_shifts','close_snapshot_id','shift close has reconciliation snapshot reference');
select has_column('public','pos_shifts','close_snapshot_sha256','shift close has immutable snapshot hash');
select has_function('public','erp_reconcile_cash_drawer','cash drawer reconciliation RPC exists');
select has_trigger('public','pos_shifts','pos_require_cash_reconciliation','shift close trigger exists');
select has_trigger('public','cash_reconciliations','pos_cash_reconciliation_immutable','cash reconciliation immutability trigger exists');

select * from finish();
rollback;
