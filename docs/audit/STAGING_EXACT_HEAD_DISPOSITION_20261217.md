# Staging Exact-Head Disposition Checkpoint — 2026-12-17

> Status: interim evidence checkpoint, not final canonical 18-domain manifest and not release approval.
> Scope: directly rechecked GitHub PRs #342–#344, their changed files/patches, exact-head Actions runs, and live Staging migration/RLS/data metadata.
> Staging project: `higoadrzxnhzbbwhdbmh`. Staging branch base observed: `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`.

## 1. Exact-head PR disposition

| PR | Owner domain | State | Exact head | Base | Disposition |
|---|---|---|---|---|---|
| #342 | 11 Finance & Accounting | Open, not merged | `0b69484eb1f96145af6f61e66c553366ab654831` | Staging `d6a7fc90...` | Keep as Finance owner candidate; exact-head CI evidence must not be treated as Staging E6. |
| #343 | 15 Admin & Access Control | Open, not merged | `e81925c60510f54b90997ad8d44686180e4723b3` | Staging `d6a7fc90...` | Keep as Admin owner candidate; default-ACL migration overlaps byte-semantically with earlier candidates (see §2). |
| #344 | 03 Order Management | Open, not merged | `ef227af88667fe7ee7744ee6127ef23411ab7f44` | Staging `d6a7fc90...` | Keep as Order owner candidate; four new Order migrations are not yet present in Staging migration history. |

All three PRs were opened against the same Staging base SHA. Do not merge them concurrently or assume later PR exact-head checks remain valid after another PR changes Staging. Rebase/retarget and rerun exact-head checks sequentially after each accepted owner PR.

## 2. Default-ACL migration duplicate disposition

The following three SQL sources were fetched from their exact PR heads and normalized by removing comments/transaction wrappers and normalizing equivalent privilege syntax. Their executable SQL statements are identical:

- PR #215: `supabase/migrations/20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql`
  - blob SHA: `6ad7d91128f28b526c5d786626af643101526890`
- PR #285: `supabase/migrations/20261212210000_admin_revoke_public_default_table_sequence_privileges.sql`
  - blob SHA: `455002d798836ea6c1711e82e048cbe873086b0b`
- PR #343: `supabase/migrations/20261216110000_admin_default_table_sequence_acl_hardening.sql`
  - blob SHA: `874f366c23f9769795d9d160323c2a0cd664b24c`

Canonical ownership recommendation: PR #343 / Domain 15 owns this unique behavior. Retain one executable migration source only. Before merging, remove or disposition the duplicate SQL files from PR #215 and #285 while preserving their unrelated unique migrations. Do not apply all three.

Canonical SQL behavior:
```sql
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated;
```

## 3. PR #344 Order migrations and replay

Exact PR #344 changed-file list contains these new migrations:

- `20261216120000_order_queue_stable_keyset_cursor.sql` — blob SHA `2933b5f0b33ca3d6be1f70a19efcba8b40d04d6c`
- `20261216123000_order_branch_failover_primary_preference.sql` — blob SHA `2ac9e8847d19525328245cb982e53b1e1384e414`
- `20261216133000_atomic_online_order_idempotency_forward.sql` — blob SHA `df18ffdf417425f37d3e8fe3717487b2634f8dc0`
- `20261216140000_order_status_notification_outbox_enqueue.sql` — blob SHA `62c6391be8097090101af3a641e5ca446082953d`

The disposable local Supabase migration replay for exact head `ef227af88667fe7ee7744ee6127ef23411ab7f44` completed successfully (run `49856714725`, job `migration-replay`, conclusion `success`). This is replay evidence only; it does not mean these migrations have been applied to Staging.

The four migration versions above do not appear in the live Staging history read in this checkpoint. Staging history currently reports 157 applied migration rows, with latest entries dated 2026-12-15.

## 4. Exact-head CI result and skipped provisioning

For PR #344 exact head `ef227af88667fe7ee7744ee6127ef23411ab7f44`, ten workflow runs completed successfully:

- Free quality checks — success
- Disposable local Supabase migration replay — success
- Free CRM disposable database replay — success
- Feature acceptance and Midtrans contracts — success
- Procurement requisition contract — success
- Procurement receiving contract — success
- Kitchen/KDS offline contract — success
- Stock transfer same-tenant boundary — success
- Staging runtime CORS probes — success
- Staging QA Finance Controller Provisioning workflow — workflow conclusion success, but its `provision-qa-finance-controller` job was **skipped** while `contract-tests` passed.

Therefore the CI set is not a proof that QA Finance Controller provisioning actually ran. Do not convert the skipped job into PASS. No workflow-dispatch action was available in this execution to run the guarded provisioning path.

## 5. Live Staging observations

Read-only database inspection returned:

- Migration history rows: 157.
- Public tables: 252; RLS enabled: 252; FORCE RLS: 88; policies: 263.
- Three RLS-enabled public tables had no policy rows:
  - `procurement_purchase_order_approval_policies` (FORCE RLS)
  - `procurement_purchase_order_transitions` (FORCE RLS)
  - `products` (RLS, not FORCE RLS)
- For all three, direct SELECT/INSERT privileges were false for `anon` and `authenticated`; SELECT/INSERT were true for `service_role`. This is consistent with server-only access but still requires owner review of intended access paths; do not add broad client grants to make the tables appear healthy.
- The three tables above returned no rows from `pg_policies`.

Read-only transaction counts observed:

| Workflow evidence table | Rows |
|---|---:|
| POS sales | 130 |
| POS tenders | 100 |
| POS immutable receipts | 100 |
| Order fulfillments | 123 |
| Payment settlements | 66 |
| Finance journal entries | 166 |
| Purchase requisitions | 0 |
| Purchase orders | 0 |
| Purchase receipts | 0 |
| Production batches | 0 |
| Production consumptions | 0 |
| Finished Goods movements | 0 |
| HR employee records | 0 |
| Supplier invoices | 0 |
| Supplier payments | 0 |

These are table counts, not reconciled transaction cohorts. They do not establish end-to-end Order-to-Cash, procurement, production/stock, Finance, or HR E6.

## 6. Release gates

- `TENANT_ISOLATION_RELEASED=false`
- `PUBLIC_TENANT_ROUTING_RELEASED=false`
- P01–P09: NOT PROVEN in this checkpoint. No authenticated cross-tenant/branch execution evidence was captured.
- E6: NOT PROVEN. Counts above are not linked transaction-level reconciliation evidence.
- Production: no mutation performed.
- Staging: no migration applied, no PR merged, no RLS/ACL policy weakened, no fixture cleanup or backfill executed.

## 7. Remaining required work

1. Complete file-level PR and inherited-delta provenance for #289–#344 and #71–#288 (per path: PR origin, base/head commit, patch, blob SHA, SQL fingerprint, dependency, owner, disposition).
2. Reconcile all duplicate and divergent migration SQL; keep one canonical executable source per behavior, preserving genuinely distinct forward migrations.
3. Complete the 18-domain owner manifest and explicit PR supersession/inheritance graph.
4. Resolve the skipped QA Finance Controller provisioning job only through its authorized workflow guard and capture actual job success.
5. Run authenticated P01–P09 against Staging, including cross-tenant/branch RPC, Edge Function, Storage, API, and ACL checks.
6. After approved sequential owner merges, verify migration history/source parity and perform transaction-level E6 reconciliation for Order-to-Cash, procurement, production-to-Finished-Goods, Finance, and HR.

This checkpoint must not be interpreted as completion of the full #71–#344 audit or authorization to merge.
