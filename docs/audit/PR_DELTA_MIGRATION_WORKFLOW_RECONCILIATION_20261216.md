
## Live reconciliation refresh — 16 Dec 2026

### GitHub inventory
- Open PR count read directly from GitHub: 34.
- Staging branch HEAD: 41dc101d5217ba6f4c758f031bbd214ac9cc390c.
- The original 51-PR changed-file manifest is retained; 34 open PRs are not equivalent to 34 canonical domain owners.
- #314/#317/#318/#319/#320 are merged; #321 is new and not yet independently reviewed or accepted. #246 is a Staging→main promotion envelope, not a domain PR.

### Live Staging database snapshot — read-only
Project higoadrzxnhzbbwhdbmh, ACTIVE_HEALTHY.
- Applied migrations: 157.
- Repository Staging migration source files: 157.
- Version/source parity: 157/157; source-only 0; applied-without-source 0; duplicate version prefixes 0.
- 252 public tables; all 252 RLS-enabled. RLS-enabled does not prove every table has a policy or that its policy is correct.
- Branches 156; tenants 3; tenant memberships 74; branch assignments 40; job positions 17.

### Measured business records and reconciliation
| Table / measure | Rows | Amount (IDR) |
|---|---:|---:|
| POS sales | 130 | 7,141,100 |
| Paid POS sales | 107 | 5,761,100 |
| Pending POS sales | 23 | 1,380,000 |
| POS tenders | 100 | 5,760,400 |
| Immutable receipts | 100 | — |
| Fulfillments | 123 | — |
| Fulfillment events | 246 | — |
| Payment settlements | 66 | 3,960,000 net |
| Finance journal entries | 166 | 9,720,400 |
| Purchase requisitions | 0 | — |
| Purchase orders | 0 | — |
| Goods receipts | 0 | — |
| Supplier invoices | 0 | — |
| AP postings | 0 | — |
| Production batches | 0 | — |
| Production consumptions | 0 | — |
| Finished Goods movements | 0 | — |
| Inventory v2 ledger | 0 | — |
| Stock transfers / counts | 0 / 0 | — |
| CRM customers / loyalty entries | 0 / 0 | — |
| HR employee records | 0 | — |

Payment/Finance:
- Settlement: 66 matched; gross Rp3,960,000; fee Rp0; net Rp3,960,000; received Rp3,960,000; all 66 reconciled.
- Finance journal: 100 POS payment postings Rp5,760,400 + 66 manual settlement postings Rp3,960,000 = Rp9,720,400.
- 30 POS sales have no tender and no receipt. Seven of these are marked paid; seven paid rows lack tender/receipt and represent Rp700. Do not backfill by inference.
- Seven sales have no fulfillment.
- The missing paid-sale tender/receipt rows remain a POS E6 blocker even though existing tender/settlement journals reconcile to each other.

### Security blockers
- Three RLS-enabled tables have no policies: procurement_purchase_order_approval_policies, procurement_purchase_order_transitions, products.
- public.pos_resolve_tenant_account_type(uuid) is executable by authenticated; review/restrict through a reviewed least-privilege migration and negative tests.
- Leaked-password protection remains disabled; retain as visible warning.

### Exact-head CI evidence for PR #321
Seven queried workflow runs completed successfully:
- Disposable local Supabase migration replay, run 49688339401: PASS.
- QA Finance provisioning contract tests, run 49688339451: PASS; actual guarded provisioning job SKIPPED in pull_request context.
- Staging workflow mutation policy audit, run 49688339416: PASS.
- Feature acceptance and Midtrans contracts, run 49688339477: PASS.
- Kitchen KDS offline contract tests, run 49688339478: PASS.
- Free quality checks, run 49688339457: PASS.
- Free CRM disposable database replay, run 49688339449: PASS.
No shared Staging P01-P09 run, actual QA Finance identity provisioning, or business transaction E6 is established by these CI runs. PR #321 has no independent review at this refresh.

### Next merge/apply controls
1. Refresh the 51→18 crosswalk with the exact current 34-open-PR inventory and PR #321's 19 changed paths.
2. Port unique files/migrations into one owner PR per domain; do not merge old-base or stacked PRs wholesale.
3. Fix/justify the 3 RLS-policy gaps and resolver EXECUTE grant before related shared Staging migrations.
4. Reconcile POS's 7 paid sales lacking tender/receipt with source evidence; no guessed historical backfill.
5. Run positive Procurement, Production/Finished Goods, Inventory, CRM and HR lifecycles; zero-row data means NOT PROVEN, not PASS.
6. Run P01-P09, exact-head E2E and an authorized migration window only after the above gates.

Release gates remain TENANT_ISOLATION_RELEASED=false and PUBLIC_TENANT_ROUTING_RELEASED=false. Production remains audit-only.
