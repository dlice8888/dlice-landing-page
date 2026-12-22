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


## 8. PR #304 seven deleted migration replacements — exact blob proof

The seven deleted SQL sources in PR #304 were fetched at its base commit `aad492893300bbaffc96619325856e46161bb8a4` and compared with the replacement paths in PR #307 at head `d55f2586e9e229e42095043653f4823bead4ef44`. For every pair, Git returned the same blob SHA and the same byte length. This is exact byte identity, not semantic similarity.

| Deleted PR #304 path | Replacement path in PR #307 | Identical blob SHA | Bytes |
|---|---|---|---:|
| `20261215130000_pin_tenant_account_resolver_execute_acl.sql` | `20261215190335_pin_tenant_account_resolver_execute_acl.sql` | `ee0350b05cfdbf005be4fcbdb2e9eeeae4ffab53` | 607 |
| `20261215150000_inventory_warehouse_bin_stock_bucket_replenishment.sql` | `20261215155325_inventory_warehouse_bin_stock_bucket_replenishment.sql` | `73de50fffd2f2f9a9b377648c0219ddd954f9f14` | 16,167 |
| `20261215170000_inventory_stocktake_v2.sql` | `20261215155327_inventory_stocktake_v2.sql` | `965a89d8d981c95fb123397d7c0c612c2b6a3f33` | 14,861 |
| `20261215180000_inventory_uom_conversion_request_approval.sql` | `20261215155329_inventory_uom_conversion_request_approval.sql` | `9b22a035eb0bd150d06cf8c19d86816a0c508ef3` | 13,439 |
| `20261215190000_inventory_bin_transfer_lifecycle.sql` | `20261215155331_inventory_bin_transfer_lifecycle.sql` | `562ed2f353e87b7e79cdf21cf33bc9c83069c048` | 19,480 |
| `20261215200000_inventory_replenishment_request.sql` | `20261215155334_inventory_replenishment_request.sql` | `727d94b38f301595d821e0c977315d0b2d2e7891` | 10,165 |
| `20261215210000_finished_goods_inventory_v2_bridge.sql` | `20261215155336_finished_goods_inventory_v2_bridge.sql` | `ead02a4f75bb55c44caecbb3298c5c2a9f839cc7` | 19,687 |

Disposition: all seven replacements are proven. Preserve one executable source per migration behavior; do not restore or apply the deleted duplicate filenames.

## 9. Procurement requisition dependency closure

PR #304's tests and release contract depend on the tenant-scoped requisition migration. The original timestamped source path `20261215220000_procurement_requisition_tenant_scope.sql` was not present on PR #304's head. PR #307 provides the canonical source under `20261215155339_procurement_requisition_tenant_scope.sql`.

Exact source blob SHA on PR #307, the clean Procurement branch, and current Staging: `059d9527693d7064debceee2a0a47fceaca88149` (15,339 bytes).

Live Staging migration history contains:
- version: `20261215155339`
- recorded name: `20261215220000_procurement_requisition_tenant_scope`

The migration is therefore applied on Staging and its executable source is present byte-identically on the Staging branch. The dependency is closed at source/history level. The actual requisition business flow remains NOT E6 because there are zero requisitions, requisition lines, POs and receipts in Staging.

## 10. QA Finance Controller provisioning — still not executed

PR #310 is merged, and its dedicated provisioning workflow ran on the PR event. The workflow completed successfully overall because its contract-test job passed; the actual `provision-qa-finance-controller` job was **skipped**. The workflow definition requires a manual `workflow_dispatch` on the `staging` branch with `confirm_qa_finance_controller_provisioning=true`. It provisions only the existing QA Auth identity through the audited HR onboarding path.

No manual dispatch run is present for PR #310's commit. Do not report the QA Finance Controller as provisioned. This environment does not expose a GitHub Actions workflow-dispatch operation in the available connected actions, so the guarded provisioning action could not be invoked here. Do not bypass it with direct SQL or Auth metadata edits.

## 11. Authenticated P01–P15 run evidence and repair

The manual Staging acceptance run `49574528494` on PR #306 head `5c3d70976fa59b5eb29f667d3c05490134d78720` ran the six distinct identities and passed preflight. Actual result:
- P01 Owner allowlisted staff action: PASS.
- P02 Branch Manager active profile: PASS.
- P03 IT non-member identity: PASS.
- P04 assigned-branch inventory read: PASS.
- P05 failed in the probe harness due to reading `resellerForeignBranch` before initialization; this is a test-code reference error, not evidence of a successful cross-tenant access.
- P06–P15 were blocked after P05; they are not PASS.

The harness reference was corrected on the reviewed candidate branch in commit `3ba056e026304815ee4b8298effb64bb04111ef6` (`foreignBranchMasked: mask(foreignBranch)`). No new manual acceptance run has executed on this corrected head. The acceptance workflow is `workflow_dispatch`-only; its rerun remains blocked pending an authorized manual dispatch on the allowed ref.

## 12. Updated release disposition

- Seven PR #304 deleted migrations: PROVEN replacement source identity.
- Procurement requisition migration: source/history dependency CLOSED; workflow data E6 remains NOT PROVEN.
- QA Finance Controller provisioning: BLOCKED / skipped manual job.
- P01–P04: PASS on the prior head.
- P05: harness failure identified and source corrected; rerun pending.
- P06–P09: NOT PROVEN (blocked in prior run).
- P10–P15: NOT PROVEN (blocked in prior run).
- E6: NOT PROVEN; current Staging has zero requisitions, POs, purchase receipts, production batches, production consumptions, Finished Goods movements, and HR employee records.


## 13. Canonical SaaS tenant P01–P09 candidate — PR #321

PR #321 is the newer OIDC-based SaaS Tenant Management candidate. Its exact head is `dfb9d0b684bb52a19b9c568b4ea492f110028cb6`. Exact-head PR CI returned seven successful workflows, including the disposable local Supabase migration replay (`49688339401`, job `migration-replay`). The free quality checks also type-check the OIDC broker and execute its claim/contract tests.

Its manual Staging acceptance workflow is correctly restricted to `workflow_dispatch` on the trusted `staging` ref and exchanges one GitHub OIDC identity for two distinct, short-lived Supabase Auth sessions (Tenant A and Tenant B). P01–P09 cover session issuance, identity/membership/branch separation, own-tenant reads, cross-tenant read denial, cross-tenant stock-transfer write denial, and direct RLS/RPC denial. The test harness does not create QA users or memberships.

However:
- No `workflow_dispatch` run exists for #321.
- Its OIDC audit migration `20261216005000_staging_machine_session_issuance_audit.sql` is not in the 157-row Staging migration history.
- PR #321 is stale/diverged from current Staging: current Staging comparison reports 31 commits ahead and 24 behind its merge base. It must be reconciled and retested against the current Staging HEAD before merge.
- Its PR-triggered QA Finance Controller workflow also passed only the contract job; the actual provisioning job was skipped.

Disposition: PR #321 is the preferred SaaS Tenant Management P01–P09 implementation candidate over the older #306 harness, subject to current-Staging rebase/port, exact-head CI, approved OIDC migration deployment, protected-secret configuration, and successful manual P01–P09 acceptance. Do not merge #306 as a parallel second tenant-isolation owner.


## 14. PR #289–#344 live disposition snapshot

This is a PR/issue state crosswalk only; it does not certify complete per-file blob/SQL provenance for every row.

| Range / PR | Live state at recheck | Disposition signal |
|---|---|---|
| #289 | Closed, unmerged | Governance crosswalk superseded by merged #319; retain evidence docs, do not treat source as runtime owner. |
| #290 | Closed, unmerged; 767 changed files; base `main` | Broad inherited branch envelope; no wholesale port. |
| #291–#294 | Closed, unmerged | Role naming, migration/ACL repair and Order readiness candidates; require source-path comparison against merged staging state before reuse. |
| #295–#296 | Closed, merged to intermediate Kitchen/Menu branches | Inherited into later clean domain PRs; not direct Staging merge evidence. |
| #297–#298 | Closed, unmerged | Security/Inventory tests and ACL source; compare with #311–#314/#317 before port. |
| #299–#302 | Closed, merged to intermediate Inventory branch | Their content is represented by later clean Inventory owner PR #314; preserve dependency lineage. |
| #303 | Closed, unmerged | Finished Goods bridge source was superseded by later clean Kitchen/Inventory path; not direct Staging evidence. |
| #304–#305 | Closed, unmerged | #304 seven migration deletions proven restored; #305 KDS source superseded by later clean #317. |
| #306 | Open | Older role-based P01–P15 harness; P05 reference repaired in commit `3ba056e...`; do not merge as a second tenant owner alongside #321. |
| #307–#309 | Closed, unmerged | Procurement integration stack; migration sources were normalized and later clean Procurement owner #318 merged. #307's old exact-head quality run failed at authenticated ERP type-check. |
| #310 | Closed, merged | Contract checks pass; manual provisioning job skipped. No QA Finance Controller provisioning proof. |
| #311–#314 | Closed, merged to Staging | Migration provenance repairs, AP source restoration and Inventory owner merge; verify current source/history parity after each subsequent migration. |
| #315–#316 | Closed, unmerged | Stacked Kitchen/Procurement candidates; superseded by clean #317/#318. |
| #317–#320 | Closed, merged to Staging | Clean Kitchen, Procurement, governance and read-only Midtrans owner paths. |
| #321 | Open | Preferred SaaS Tenant Management OIDC P01–P09 candidate; 7 exact-head CI workflows succeeded, including disposable migration replay. Manual acceptance not run; branch is stale/diverged from current Staging and OIDC audit migration is not applied. |
| #322–#339 | Issues, not PRs | Domain ownership/implementation tracking records; keep separate from PR file inventory. |
| #340–#341 | Closed, unmerged | Earlier Finance owner revisions, superseded by #342 v3. |
| #342 | Open | Finance owner candidate, exact head `0b69484...`; not merged. |
| #343 | Open | Admin ACL owner candidate, exact head `e81925...`; not merged. SQL behavior duplicates #215/#285 default-ACL migration. |
| #344 | Open | Order owner candidate, exact head `ef227af...`; exact-head workflow set passed, but no Staging merge or E6. |
| #345 | Open draft | This evidence checkpoint only; no application or database mutation. |

## 15. Remaining provenance work — explicit incomplete scope

The existing PR36 and PR51 manifests provide paginated changed paths, and the live crosswalk maps the 18 domains. Those artifacts do not contain a complete tuple for every path of every PR: source PR, exact base/head, per-file blob SHA at the source head, patch/SQL fingerprint, inherited-parent owner, target canonical owner, and final port disposition.

The complete #71–#288 and #289–#344 file-level blob/SQL ledger is therefore **NOT COMPLETE**. In particular, inherited deltas in stacked branches and all superseded PRs still require per-file source/target blob comparison. No bulk port or closure is authorized by the existing path-only manifests.

No migration or application mutation was made as part of this checkpoint.


## 16. Additional live Staging security-advisor and E6 checks

Supabase Security Advisor returned:
- INFO `rls_enabled_no_policy`: three tables — `procurement_purchase_order_approval_policies`, `procurement_purchase_order_transitions`, and `products`.
- WARN `authenticated_security_definer_function_executable`: `public.pos_resolve_tenant_account_type(uuid)`.
- WARN `auth_leaked_password_protection`: leaked-password protection is disabled in Auth configuration.

Read-only ACL inspection confirms the three no-policy tables deny table SELECT/INSERT to `anon` and `authenticated`; `service_role` has the observed server-side privileges. Do not add client grants or generic permissive policies just to clear the INFO finding. Their server-only access contract should be retained and covered by explicit ACL tests.

The `pos_resolve_tenant_account_type(uuid)` finding is an intentional guarded exception in current SQL: it is SECURITY DEFINER, `search_path=''`, callable by authenticated but not anon/service_role; the function requires `auth.uid()`, then active tenant membership or server-controlled `app_metadata.platform_owner=true`, and only returns active/trial tenant account type. Keep this exception only with exact pgTAP/runtime proof; do not blindly revoke it without checking its authenticated UI caller. Leaked-password protection is a project Auth setting and needs authorized project configuration, not a migration.

Updated read-only Staging counts and relational gaps:
- 130 POS sales; 100 sales with tenders; 100 with immutable receipt; 123 with fulfillment.
- 30 sales have no tender, no receipt, and no direct source-id Finance journal match; 7 sales have no fulfillment. The 30 are not presumed invalid until legacy/payment-model classification is complete.
- 66 settlements and 166 Finance journals (100 `pos_sale_payment`, 66 `pos_manual_settlement`); all 166 journals are posted, but these totals alone do not prove per-order reconciliation.
- 0 requisitions/lines, 0 POs/PO lines, 0 purchase receipts, 0 production batches, 0 production consumptions, 0 Finished Goods movements, and 0 HR employee records.

No synthetic test transaction was inserted. Transaction-level E6 remains NOT PROVEN for all six requested journeys.


## 17. Finance owner merge and Staging application

PR #342 was marked ready after its six exact-head PR workflows passed (including disposable PostgreSQL migration replay), then merged sequentially to Staging with expected head SHA `0b69484eb1f96145af6f61e66c553366ab654831`.

- Merge commit: `176d77c313cac508235fad7a3b67c355725e8023`.
- Finance migration source blob: `096ff7715546cf97e3442e4dfd0def1b259524a8` (15,048 bytes).
- The migration was applied to Staging successfully using the approved migration operation.
- Supabase recorded version `20261216191513`, name `20261216100000_harden_historical_cash_backfill_source_evidence`; Staging migration history is now 158 rows.
- The migration changes the guarded Finance RPC and ACL only. No historical Cash sale was posted: POS sales 130, tenders 100, receipts 100, journals 166 and prior-period adjustments 0 remain unchanged.
- Live ACL after application: new adjustment-posting RPC is executable only by `service_role`; old tender-backfill RPC is not executable by anon, authenticated or service_role.

The Staging project does not have the pgTAP extension installed, so the repository pgTAP SQL files cannot be run directly there (`plan(integer)` is unavailable). Exact-head disposable replay passed before merge; live SQL checks verified function existence, SECURITY DEFINER with empty search_path, and the required execute-privilege matrix. No pgtap extension was installed on Staging.

## 18. Source/history filename reconciliation follow-up

The remote `apply_migration` operation generated applied version `20261216191513` while preserving migration name `20261216100000_harden_historical_cash_backfill_source_evidence`. The merged repository source filename still carried the old prefix `20261216100000`, so source/history version parity required a filename-only rename.

PR #346 was opened from current Staging to rename the file to `20261216191513_harden_historical_cash_backfill_source_evidence.sql`. The blob remains exactly `096ff7715546cf97e3442e4dfd0def1b259524a8`; SQL content is unchanged. PR #346 currently has no exact-head Actions run and must not be merged until its exact-head CI and disposable migration replay are observed. Do not edit `schema_migrations` manually.

After #342 merge, #343 and #344 are each one commit behind current Staging and diverged. Their old exact-head CI is not current-base acceptance; rebase/port and rerun checks before considering either owner merge.


## 19. Subsequent Staging owner merges and ACL proof

### Finance source parity
- PR #346 merged after exact-head CI and disposable migration replay.
- Merge commit: `08bb28a31bb92e364ab8949c87cba4264bc2fb1d`.
- The repository source path now uses applied version `20261216191513`; the SQL blob remains `096ff7715546cf97e3442e4dfd0def1b259524a8`.

### Admin & Access Control canonical owner
- Stale #343 was closed and replaced by clean current-base #348; intermediate #347 was also closed when #346 advanced Staging.
- PR #348 merged at `3bb7f4f0e3616b6cafdd9b01fa222b2297524f7b`.
- Canonical SQL blob: `874f366c23f9769795d9d160323c2a0cd664b24c`, 691 bytes.
- Staging application succeeded. Supabase history records version `20261216193020`, name `20261216110000_admin_default_table_sequence_acl_hardening`; history count 159.
- Live pg_default_acl check after application: public-schema postgres default TABLE/SEQUENCE grants no longer include PUBLIC, anon or authenticated; postgres and service_role grants remain. Existing relation ACLs were not changed by this DEFAULT PRIVILEGES migration.
- Four disposable pgTAP assertions passed. Full migration replay on #348's exact head passed on rerun after one transient runtime fixture 401 on the first attempt.
- PR #349 merged at `1770fd4c5a195c178d5cdd2cb2f3211e8e4d3575` after all six exact-head CI workflows and disposable PostgreSQL replay passed. The old `20261216110000_...sql` path is absent; canonical source `20261216193020_admin_default_table_sequence_acl_hardening.sql` is present with the same blob `874f366c23f9769795d9d160323c2a0cd664b24c`. Migration history version `20261216193020` remains the applied record; no reapplication or schema_migrations edit.

## 20. PR #344 — 24-path file-level manifest at original head

Source PR #344 head: `ef227af88667fe7ee7744ee6127ef23411ab7f44`; original base: `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`. All blob SHAs below were fetched at that exact head. At the time of the comparison it was 38 commits ahead and 2 behind current Staging after #348. The old #344 PR is now closed unmerged and superseded by #350.

| Path | Blob SHA | Bytes | Disposition |
|---|---|---:|---|
| `docs/audit/ORDER_MANAGEMENT_PORT_20261216.md` | `7f6c2d8e3b76f9e89edfdbf2f03d0e5efea4fb0f` | 7,967 | Replace with current-base audit note in clean owner port |
| `docs/implementation/ORDER_MANAGEMENT_GAP_IMPLEMENTATION_CONTRACT_2026-12-14.md` | `fa7bfadf405ca44ff47fe53368ffa733e064ffcd` | 14,822 | Inherited from #284; same blob |
| `docs/release/2026-12-14-order-management-shared-security-dependency-replay.md` | `2654522aa3f2eefff3de70f7b53b5e7be960551d` | 2,284 | Inherited from #284; same blob |
| `index.html` | `ced463c3e22275b42784900934dd17ef16adb1d7` | 49,424 | Inherited from #284; same blob |
| `src/order-cancellation-history.mjs` | `09ad465db5b2a00cca705ee38a16683ea3a39a76` | 4,411 | Inherited from #284; same blob |
| `src/supabase-order-workflow-adapter.mjs` | `30c787e0c34b17dd0546f6b1349ace37d3936b34` | 5,736 | Inherited from #284; same blob |
| `supabase/functions/dlice-orders/index.ts` | `d36f790e3c8c09ba4333db9c3676d0bd8f5e2273` | 467,195 | Unique Order action/checkout/queue patch relative to #284 and Staging |
| `supabase/migrations/20261216120000_order_queue_stable_keyset_cursor.sql` | `2933b5f0b33ca3d6be1f70a19efcba8b40d04d6c` | 3,465 | Byte-identical to #284 source under 20261214120000 path |
| `supabase/migrations/20261216123000_order_branch_failover_primary_preference.sql` | `2ac9e8847d19525328245cb982e53b1e1384e414` | 14,681 | Byte-identical to #284 source under 20261214123000 path |
| `supabase/migrations/20261216133000_atomic_online_order_idempotency_forward.sql` | `df18ffdf417425f37d3e8fe3717487b2634f8dc0` | 13,206 | Byte-identical to #284 source under 20261214133000 path |
| `supabase/migrations/20261216140000_order_status_notification_outbox_enqueue.sql` | `62c6391be8097090101af3a641e5ca446082953d` | 6,796 | Byte-identical to #284 source under 20261214140000 path |
| `supabase/tests/online_order_idempotency.test.sql` | `800ab4aa7d194b0d7ee5f7fd3d00d4f96c3982b9` | 8,120 | Test source |
| `supabase/tests/order_branch_failover_contract.test.sql` | `250d242cffccfe95e96499b60181bc4402c97d77` | 6,208 | Test source |
| `supabase/tests/order_notification_enqueue_contract.test.sql` | `2503bc9d556c4fc379dfca75306642e881ec793d` | 2,459 | Test source |
| `tests/contracts/delivery-proof-private-access-contract.test.mjs` | `0da47943514b181d513cddf2c663b185e09b8f1e` | 2,145 | Updated edge-action inventory 281→283 |
| `tests/contracts/online-order-idempotency-contract.test.mjs` | `991be676ef8c37b6d666c346c6a19b1e59c94212` | 2,477 | New idempotency contract |
| `tests/contracts/order-branch-failover-contract.test.mjs` | `14ad7e654655370aea5bc916c59be8e91d35eb6e` | 1,753 | New failover contract |
| `tests/contracts/order-cancellation-history.test.mjs` | `5a53264ef86604b4159e17b91a642ce32463fcd4` | 8,135 | Cancellation-history contract |
| `tests/contracts/order-delivery-branch-failover.test.mjs` | `6cf2d259749f3be3208eaf6f0de8b40c93aba87c` | 2,555 | New delivery/failover contract |
| `tests/contracts/order-edge-actions.test.mjs` | `962d6beca0bfb81c2f24540802aaaf2f5fea874c` | 2,200 | New Edge action contract |
| `tests/contracts/order-management-sql-draft.test.mjs` | `e9e58ba29c1c3f5af26f46b88c9f1b1f51b09854` | 7,662 | Updated SQL-draft contract |
| `tests/contracts/order-queue-stable-keyset-cursor.test.mjs` | `217a4a2f98f0dd6178faff342c4f4fd3d49b0d8c` | 1,941 | New keyset-cursor contract |
| `tests/contracts/supabase-order-workflow-adapter.test.mjs` | `cc5bfdd5f66831cc3ab00dbd20f4d5805ade15fe` | 4,554 | Updated adapter contract |
| `tests/runtime/dlice-orders-auth-action-probes.mjs` | `d19215702d52d98b8384fc47c861619be0b03472` | 5,384 | Updated runtime action inventory 281→283 |

The four #344 migrations were each compared with their #284 predecessor and found byte-identical; only timestamped filenames differ. Their versions `20261216120000`, `20261216123000`, `20261216133000`, `20261216140000` are absent from live Staging history. No SQL from #344 has been applied to Staging.

Existing Staging dependencies were verified for order timeline, cancellation/refund and branch reservation functions. The new failover wrapper and online-order idempotency objects are supplied by the candidate migrations. These 24 audited paths were ported from a fresh current-Staging base into #350 (25 files including updated audit/release docs); do not merge #344's stale branch directly.

## 21. Updated canonical 18-domain ownership snapshot

The owner issue map is #322–#339, one issue per domain. Current PR owner candidates/merged owners from the live crosswalk:
- Domain 01 Executive Command Center: #163 open.
- Domain 02 POS & Checkout: #181 open.
- Domain 03 Order Management: #350 open, fresh current-Staging owner PR with 25 files (24 audited source paths plus current-base docs); exact-head CI pending. #344 closed unmerged as superseded; #284 remains open pending full residual disposition.
- Domain 04 Kitchen & Production: #317 merged.
- Domain 05 Menu & Recipe: #286 merged.
- Domain 06 Inventory & Warehouse: #314 merged; #287 remains open for owner-authorized tenant catalog mapping.
- Domain 07 Procurement & Supplier: #318 merged; #225, #279 and #288 remain open and require file-level residual disposition.
- Domains 08 Branch Operations, 09 Delivery & Fulfillment, 10 CRM & Loyalty, 13 Franchise & Expansion and 14 BI & Analytics: no verified unique current owner PR in this snapshot.
- Domain 11 Finance & Accounting: #342 merged.
- Domain 12 HR & Workforce: #146 remains open; HR E6 is not proven.
- Domain 15 Admin & Access Control: #348 merged; #349 is filename provenance only.
- Domain 16 SaaS Tenant Management: #321 open, OIDC acceptance candidate; stale versus current Staging and manual P01–P09 not run.
- Domain 17 Integrations & Automation: #320 merged; #107 remains open for runtime-config residual.
- Domain 18 Quality / Compliance / Security: #319 merged.

This is a canonical owner/status snapshot, not a claim that all 18 domains have complete file-level provenance. #71–#288 inherited/stacked-branch file/blob/SQL ledger remains incomplete; #289–#344 file-level audit is complete only for the explicit PRs and paths documented above, not every PR in the range.


## 22. Order Management Staging application and final filename parity

- PR #350 merged to Staging at `a483c3d2dbde965b49ba3559313bdc19c85e614c`.
- Its exact-head CI included successful full disposable PostgreSQL migration replay and all Order-related contracts. The full quality suite passed after its initial run; all final PR-head workflows passed.
- Four Order migrations applied sequentially. Live Supabase history:
  - `20261216194403` — `order_queue_stable_keyset_cursor`
  - `20261216194408` — `order_branch_failover_primary_preference`
  - `20261216194411` — `atomic_online_order_idempotency_forward`
  - `20261216194413` — `order_status_notification_outbox_enqueue`
- PR #351 merged filename-only parity at `9de29b1ea1a5c0cd3756cdf242e38515992888e6`. All four source blobs match their pre-rename exact blob SHAs and byte counts; old timestamped paths are absent. No SQL reapplication and no `schema_migrations` edit.
- PR #351 exact-head quality, CRM replay, KDS, feature/Midtrans and disposable PostgreSQL migration replay all passed after the four contract tests were corrected to read the applied Staging filename prefixes.
- Post-merge push workflows are running at this checkpoint; their final conclusions are not yet recorded.

## 23. Current release acceptance after Order migration

- Staging migration history: 163 rows, including all four Order versions and prior #304 replacement / requisition / Finance / Admin ACL records.
- Live Order ACL/RLS: `online_order_idempotency` RLS enabled; anon/authenticated SELECT denied; service_role SELECT allowed. Order RPCs checked deny anon/authenticated EXECUTE and allow service_role EXECUTE.
- Read-only ledger counts at this checkpoint: orders 7; order_items 21; order timeline events 0; order notification outbox 0; online idempotency rows 0; purchase orders/items/receipts/receipt items 0; supplier invoices 0; production batches/consumptions/outputs 0; Finished Goods movements 0; HR employee records 0; Finance journal entries 166.
- These are data-presence checks, not E6 reconciliation. No synthetic rows were inserted.
- P01–P09 authenticated runtime run remains NOT EXECUTED. The earlier #306 run failed in the test harness at P05; #321 contains the two-session OIDC approach but remains stale and has not completed its manual acceptance dispatch.
- QA Finance Controller provisioning remains SKIPPED in the workflow. Contract tests pass; the actual provisioning job does not run on pull_request/push events.
- No workflow-dispatch action is exposed by the connected GitHub toolset. Do not replace the approved manual workflow path with direct Auth metadata edits or SQL inserts.

## 24. Resolved owner PR replacements

- #346 merged as Finance migration filename/history parity.
- #343 closed unmerged; its Admin ACL behavior is owned by clean current-Staging PR #348, merged and applied. #349 then aligned the source filename with applied history.
- #344 closed unmerged; its audited 24-path Order source port is owned by clean current-Staging PR #350, merged and applied. #351 aligned the four migration source filenames with applied history.
- #284 remains open for residual file-level disposition; #344 closure does not close its inherited or other unique files.
- #351 is a provenance-only rename PR; no behavior changes are included in it.

## 25. Remaining global provenance scope

The current PR metadata index contains 255 PR records in the requested #71–#344 range. #170 is not a pull request (404 from the PR endpoint), and #322–#339 are issue records, not PRs. A full file-by-file blob/SQL manifest for all 255 PRs has NOT been completed by this checkpoint. The existing manifests are detailed for selected owners and supersession chains, not a complete per-file inventory for the full range. Do not mark the 18-domain canonical manifest as complete until every PR's changed path, exact base/head SHA, file blob, SQL fingerprint, inherited parent owner, dependency and unique canonical owner has been reconciled.


## Additional file-level provenance continuation — 2026-12-17

- PR #73/#74 snapshot: #73 has 126 changed files / 45 migration paths; #74 has 162 / 52. #79 is an older inherited snapshot and is 35 commits behind #74 with no ahead commits.
- All 52 migration sources in #74 are mapped to current Staging: 48 exact path/blob matches; four historical paths map to normalized or hardened current sources. The 12 migration files in #141 were independently fetched at both PR head and current Staging and all 12 blobs/byte counts match.
- PR #77/#78 migration duplicates resolve to #138 hardened source and #141 normalized versions. PR #86/#90/#98 branch-worker migration resolves to one applied source. PR #109/#112 source SQL is byte-identical to the applied #141 normalized paths. PR #120/#122 migration sources are mapped to current applied paths; four #120 service-role guards were hardened from `auth.role()` to JWT role claim in the current source.
- PR #123's old online-idempotency SQL is superseded by #350's forward migration, which adds server-side pricing resolution and immutable price snapshots. PR #125/#127 order-expiry source is byte-identical across those PRs; #127 payment-proof and stale-attempt migrations remain unapplied.
- Current file-level slice and exact blob/byte evidence: `docs/audit/PR_FILE_PROVENANCE_071_103_VERIFIED_SLICE_20261217.md`.
- Current 18-domain disposition: `docs/audit/CANONICAL_18_DOMAIN_OWNER_MAP_20261217.md`. It marks unassigned domains and multi-PR domains rather than inventing a single owner.

## Current staging acceptance refresh

- PR #350 merged to Staging at `a483c3d2dbde965b49ba3559313bdc19c85e614c`; all ten exact-head PR workflows succeeded, including disposable PostgreSQL migration replay.
- PR #351 merged at `9de29b1ea1a5c0cd3756cdf242e38515992888e6`; filename-only Order migration parity is preserved byte-for-byte.
- Staging migration history: 163 rows; Order applied versions `20261216194403`, `20261216194408`, `20261216194411`, `20261216194413`.
- Order RLS/ACL: `online_order_idempotency` RLS enabled; anon/authenticated SELECT denied, service_role SELECT allowed; checked Order RPCs deny anon/authenticated EXECUTE and allow service_role.
- QA Finance provisioning job remains `skipped` (contract-tests passed). P01–P09 have no current-head authenticated run. E6 is not proven.
- Read-only E6 counts: orders 7, order_items 21, order timeline events 0, notification outbox 0, online_order_idempotency 0; purchase requisitions/POs/receipts 0; production batches/consumptions/outputs 0; Finished Goods movements 0; HR employee records 0; Finance journal entries 166.
