# PR36 — 29 file-level occurrence semantic adjudication

- Repository: `dlice8888/dlice-landing-page`
- Target staging HEAD: `553e0b4e69da60b8de4a4d6d0d90176637a963ec`
- Source manifest: `docs/audit/provenance/PR36_FILE_MANIFEST_REBUILT_553_BATCH_02.json`
- Source manifest blob SHA: `ff021002a0a8da183422708ac2cc91a21e8c52b6`
- Manifest scope: batch 09–16; 2,576 occurrences; exactly 29 `PRESENT_UNDER_OTHER_PATH` rows.
- Validation: source Git blob fetched by exact SHA for all 29; each has an exact SHA/content match at a receiver path. Seven SQL occurrences also have an active canonical migration path with a different blob SHA and were semantically diffed against that active receiver.
- No staging or production mutation; no migrations replayed; this report is an audit artifact only.

## Decision summary

| Decision | Count |
|---|---:|
| ABSORB | 25 |
| SUPERSEDED | 2 |
| REPLACE | 2 |
| KEEP | 0 |
| DROP | 0 |

## Occurrence ledger

| # | PR | Source path | Source blob SHA | Bytes | Patch fingerprint (diagnostic) | Receiver path | Receiver blob SHA | Decision |
|---:|---:|---|---|---:|---|---|---|---|
| 1 | 217 | `.github/workflows/staging-p0-http.yml` | `37a090c36c37fdd5a0b8efe8309b5568515df4dd` | 3937 | `4a5cc4793dddbdba` | `docs/legacy-staging-artifacts/staging-p0-http-tenant-a-b.yml` | `37a090c36c37fdd5a0b8efe8309b5568515df4dd` | **SUPERSEDED** |
| 2 | 217 | `supabase/migrations/20261128101500_executive_sales_monitor.sql` | `58ef1c259ce1dc4f5864b9402c05b6d6b284a707` | 31295 | `562e8d0fdf4dfa05` | `supabase/migrations/20261129104905_20261128101500_executive_sales_monitor.sql` | `58ef1c259ce1dc4f5864b9402c05b6d6b284a707` | **ABSORB** |
| 3 | 217 | `supabase/migrations/20261128102000_executive_approval_center.sql` | `607ab5f3a2cfb5defe5e9cf91a71f2910846bdb2` | 42247 | `a554c9d572edf97f` | `supabase/migrations/20261129104739_20261128102000_executive_approval_center.sql` | `2718f27ac73cb9adcb9afc222f8a7c03425a7674` | **ABSORB** |
| 4 | 217 | `supabase/migrations/20261128103000_pos_shift_cash_workflow.sql` | `18f2ab2bef55ca01aa4833b28b6e65e4af9d397f` | 24719 | `f295953d5b262364` | `supabase/migrations/20261129104908_20261128103000_pos_shift_cash_workflow.sql` | `18f2ab2bef55ca01aa4833b28b6e65e4af9d397f` | **ABSORB** |
| 5 | 217 | `supabase/migrations/20261128103500_order_state_transition_atomic.sql` | `6bc1e551224f65efabd11f7a4b420296aec0ed70` | 13791 | `e718bf575569f937` | `supabase/migrations/20261129104911_20261128103500_order_state_transition_atomic.sql` | `522d5b0e68c0e8e556ef5ec64832f6877ca4f37d` | **REPLACE** |
| 6 | 217 | `supabase/migrations/20261128104000_pos_sale_fulfillment_types.sql` | `499ac1ec9480dad0f89967ceacfe3b1e0e31a2c1` | 11177 | `df9323d0094b40ad` | `supabase/migrations/20261129104914_20261128104000_pos_sale_fulfillment_types.sql` | `499ac1ec9480dad0f89967ceacfe3b1e0e31a2c1` | **ABSORB** |
| 7 | 217 | `supabase/migrations/20261129050000_menu_recipe_workflows.sql` | `a8c5d72b96d6b028609c99b809dafcb830eb1eff` | 59775 | `dee2916b32566317` | `supabase/migrations/20261129104916_20261129050000_menu_recipe_workflows.sql` | `abffa343058a48c07e722dbb12f172540aed28a4` | **ABSORB** |
| 8 | 217 | `supabase/migrations/20261129051000_kitchen_production_workflows.sql` | `c60994be66b77b9e8c32f38869ac61e701d2ca45` | 64520 | `d869e83587809725` | `supabase/migrations/20261129104919_20261129051000_kitchen_production_workflows.sql` | `c60994be66b77b9e8c32f38869ac61e701d2ca45` | **ABSORB** |
| 9 | 217 | `supabase/migrations/20261129153600_pos_manual_approval_atomic_tender_finalize.sql` | `622999519057e4d563faf9faa44e4cb473e57b52` | 4083 | `833be36ac54bf645` | `supabase/migrations/20261129163650_pos_manual_approval_atomic_tender_finalize.sql` | `622999519057e4d563faf9faa44e4cb473e57b52` | **ABSORB** |
| 10 | 217 | `supabase/migrations/20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` | 7646 | `44771dc0ab1fe0fd` | `supabase/migrations/20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` | **ABSORB** |
| 11 | 217 | `supabase/migrations/20261130102500_kds_ticket_item_tenant_scope.sql` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` | 2201 | `c2c660b7593fbeaa` | `supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` | **ABSORB** |
| 12 | 217 | `supabase/migrations/20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` | 3745 | `38e3729def3f63f4` | `supabase/migrations/20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` | **ABSORB** |
| 13 | 217 | `supabase/migrations/20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `0b7236e8ff2843f93e14ef97d10649d62b534539` | 1297 | `7c97750fbeac79ee` | `supabase/migrations/20261129172434_20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `0b7236e8ff2843f93e14ef97d10649d62b534539` | **ABSORB** |
| 14 | 217 | `supabase/migrations/20261130120000_crm_customer_segmentation_atomic.sql` | `516f6ea0dc61e0ff84134f1a6765678ae42153a9` | 15502 | `f8a2b38821e379ef` | `supabase/migrations/20261129190914_crm_customer_segmentation_atomic.sql` | `516f6ea0dc61e0ff84134f1a6765678ae42153a9` | **ABSORB** |
| 15 | 217 | `supabase/migrations/20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | `d0d0423e64be5008a9b8b194e8846f5aeadda89b` | 2707 | `ef24d656c6f8618c` | `supabase/migrations/20261129191152_pos_midtrans_snap_v4_redirect_allowlist.sql` | `d0d0423e64be5008a9b8b194e8846f5aeadda89b` | **ABSORB** |
| 16 | 217 | `supabase/migrations/20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql` | `a44e8b3d9e6c7cd1c056d0c0ee1d042c64467bfe` | 4679 | `c55880b8c67278fc` | `supabase/migrations/20261203130840_pos_cash_reconciliation_idempotency_close_gate.sql` | `c508b508bd7d02ea515dd9542aab7ce00f7ab5c1` | **ABSORB** |
| 17 | 217 | `supabase/migrations/20261203123000_pos_cash_tender_allocation_forward_fix.sql` | `d0c067e176c2c1502dfbc3c84270c241e50e552d` | 1790 | `0430d5c2dc53f741` | `supabase/migrations/20261203130700_pos_cash_tender_allocation_forward_fix.sql` | `401b47e56c4e957ca8b3efd27cbf6129b8775023` | **ABSORB** |
| 18 | 217 | `supabase/migrations/20261203130000_pos_sale_tenant_recipe_bom_consumption.sql` | `b5329a4a590e79852c3e2d80a2aae08e1e0b2b88` | 26568 | `4bd5149e767f1215` | `supabase/migrations/20261203140622_pos_sale_tenant_recipe_bom_consumption.sql` | `b5329a4a590e79852c3e2d80a2aae08e1e0b2b88` | **ABSORB** |
| 19 | 217 | `supabase/migrations/20261203134000_pos_cash_preallocated_tender_finalization.sql` | `ea521bee1fe8bd5b64d4372a6bbdc6e096d908f1` | 2978 | `863166b58abe47b4` | `supabase/migrations/20261203140629_pos_cash_preallocated_tender_finalization.sql` | `6770bef0462f2f451aba4ccbea88953e4c03f3bc` | **REPLACE** |
| 20 | 217 | `supabase/migrations/20261203140000_tenant_cashier_membership_access_atomic.sql` | `e093a748552a3ea0d26a9eb464d8d76c50b9004d` | 6640 | `66875b661299374c` | `supabase/migrations/20261203130729_tenant_cashier_membership_access_atomic.sql` | `6cecf3658924f7435f327bd8690b67adef62cf3a` | **ABSORB** |
| 21 | 217 | `tests/staging/run-p0-with-login.mjs` | `0ac87f9baf046d0ace95d6426e8bf4ba45a5c4dc` | 4448 | `39d6d06388ce2aa5` | `docs/legacy-staging-artifacts/run-p0-with-login-tenant-a-b.mjs` | `0ac87f9baf046d0ace95d6426e8bf4ba45a5c4dc` | **SUPERSEDED** |
| 22 | 225 | `supabase/migrations/20261205151704_procurement_po_approval.sql` | `30ef086d776352f76eaf9776001f91d90e2e0b6b` | 31273 | `0e25af5b827904de` | `supabase/migrations/20261206063012_procurement_po_approval.sql` | `30ef086d776352f76eaf9776001f91d90e2e0b6b` | **ABSORB** |
| 23 | 278 | `supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql` | `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` | 34165 | `a8cce0b5c4706f67` | `supabase/migrations/20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql` | `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` | **ABSORB** |
| 24 | 278 | `supabase/migrations/20261205120000_harden_historical_cash_backfill_source_evidence.sql` | `096ff7715546cf97e3442e4dfd0def1b259524a8` | 15048 | `909006f743606926` | `supabase/migrations/20261216191513_harden_historical_cash_backfill_source_evidence.sql` | `096ff7715546cf97e3442e4dfd0def1b259524a8` | **ABSORB** |
| 25 | 284 | `supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql` | `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` | 34165 | `a8cce0b5c4706f67` | `supabase/migrations/20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql` | `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` | **ABSORB** |
| 26 | 284 | `supabase/migrations/20261214120000_order_queue_stable_keyset_cursor.sql` | `2933b5f0b33ca3d6be1f70a19efcba8b40d04d6c` | 3465 | `1d0e16f1c486a0ef` | `supabase/migrations/20261216194403_order_queue_stable_keyset_cursor.sql` | `2933b5f0b33ca3d6be1f70a19efcba8b40d04d6c` | **ABSORB** |
| 27 | 284 | `supabase/migrations/20261214123000_order_branch_failover_primary_preference.sql` | `2ac9e8847d19525328245cb982e53b1e1384e414` | 14681 | `3e0af8f4ec16e55d` | `supabase/migrations/20261216194408_order_branch_failover_primary_preference.sql` | `2ac9e8847d19525328245cb982e53b1e1384e414` | **ABSORB** |
| 28 | 284 | `supabase/migrations/20261214133000_atomic_online_order_idempotency_forward.sql` | `df18ffdf417425f37d3e8fe3717487b2634f8dc0` | 13206 | `13f1401a10641033` | `supabase/migrations/20261216194411_atomic_online_order_idempotency_forward.sql` | `df18ffdf417425f37d3e8fe3717487b2634f8dc0` | **ABSORB** |
| 29 | 284 | `supabase/migrations/20261214140000_order_status_notification_outbox_enqueue.sql` | `62c6391be8097090101af3a641e5ca446082953d` | 6798 | `b4d7b8c414d9bab8` | `supabase/migrations/20261216194413_order_status_notification_outbox_enqueue.sql` | `62c6391be8097090101af3a641e5ca446082953d` | **ABSORB** |

## Semantic evidence and rationale

1. **SUPERSEDED — PR #217 — `.github/workflows/staging-p0-http.yml`**  
   Legacy password-based fixed Tenant A/B workflow archived; replaced by read-only role-based P01-P09 tenant isolation acceptance. Explicit archive README and contract test prohibit restoring/dispatching legacy workflow.
2. **ABSORB — PR #217 — `supabase/migrations/20261128101500_executive_sales_monitor.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
3. **ABSORB — PR #217 — `supabase/migrations/20261128102000_executive_approval_center.sql`**  
   Active receiver is an additive superset: source SQL lines retained; receiver adds explicit seed of existing-tenant approval policies.
4. **ABSORB — PR #217 — `supabase/migrations/20261128103000_pos_shift_cash_workflow.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
5. **REPLACE — PR #217 — `supabase/migrations/20261128103500_order_state_transition_atomic.sql`**  
   Active receiver materially changes refund validation from product_subtotal to sum of paid payment records; source implementation is not behavior-equivalent. Use current receiver version; exact-head disposable replay remains required.
6. **ABSORB — PR #217 — `supabase/migrations/20261128104000_pos_sale_fulfillment_types.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
7. **ABSORB — PR #217 — `supabase/migrations/20261129050000_menu_recipe_workflows.sql`**  
   Active receiver preserves source SQL and adds tenant-scoped inventory mapping function and owner/service-role checks.
8. **ABSORB — PR #217 — `supabase/migrations/20261129051000_kitchen_production_workflows.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
9. **ABSORB — PR #217 — `supabase/migrations/20261129153600_pos_manual_approval_atomic_tender_finalize.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
10. **ABSORB — PR #217 — `supabase/migrations/20261130102000_pos_cash_tender_receipt_finance_finalization.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
11. **ABSORB — PR #217 — `supabase/migrations/20261130102500_kds_ticket_item_tenant_scope.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
12. **ABSORB — PR #217 — `supabase/migrations/20261130103000_admin_profile_audited_security_definer_owner_guard.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
13. **ABSORB — PR #217 — `supabase/migrations/20261130110000_tenant_invite_auth_lookup_security_definer.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
14. **ABSORB — PR #217 — `supabase/migrations/20261130120000_crm_customer_segmentation_atomic.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
15. **ABSORB — PR #217 — `supabase/migrations/20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
16. **ABSORB — PR #217 — `supabase/migrations/20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql`**  
   Active receiver differs only in comments; executable SQL body is unchanged after comment/whitespace normalization.
17. **ABSORB — PR #217 — `supabase/migrations/20261203123000_pos_cash_tender_allocation_forward_fix.sql`**  
   Active receiver differs only in comments; executable SQL body is unchanged after comment/whitespace normalization.
18. **ABSORB — PR #217 — `supabase/migrations/20261203130000_pos_sale_tenant_recipe_bom_consumption.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
19. **REPLACE — PR #217 — `supabase/migrations/20261203134000_pos_cash_preallocated_tender_finalization.sql`**  
   Active receiver removes explicit COMMIT from source migration; transaction-boundary behavior differs and must be verified by disposable PostgreSQL replay.
20. **ABSORB — PR #217 — `supabase/migrations/20261203140000_tenant_cashier_membership_access_atomic.sql`**  
   Active receiver SQL body is identical after comment/whitespace normalization; only formatting/newline differs.
21. **SUPERSEDED — PR #217 — `tests/staging/run-p0-with-login.mjs`**  
   Legacy password-grant runner with fixed Tenant A/B fixtures is archived; current role-based read-only P01-P09 runner is the acceptance path.
22. **ABSORB — PR #225 — `supabase/migrations/20261205151704_procurement_po_approval.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
23. **ABSORB — PR #278 — `supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
24. **ABSORB — PR #278 — `supabase/migrations/20261205120000_harden_historical_cash_backfill_source_evidence.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
25. **ABSORB — PR #284 — `supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
26. **ABSORB — PR #284 — `supabase/migrations/20261214120000_order_queue_stable_keyset_cursor.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
27. **ABSORB — PR #284 — `supabase/migrations/20261214123000_order_branch_failover_primary_preference.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
28. **ABSORB — PR #284 — `supabase/migrations/20261214133000_atomic_online_order_idempotency_forward.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.
29. **ABSORB — PR #284 — `supabase/migrations/20261214140000_order_status_notification_outbox_enqueue.sql`**  
   Exact source Git blob SHA is present in an active canonical receiver path; byte-identical content verified.

## Important limitations / release gate

- FNV-1a patch fingerprints are diagnostic only, not cryptographic integrity proofs. Git blob SHA-1 plus manifest byte count is the primary identity evidence.
- For `ABSORB`, exact byte-identical active receiver presence proves content inclusion, not that the migration has been applied to staging.
- `REPLACE` decisions #5 and #19 identify the active receiver implementation as the replacement; neither is runtime-accepted until exact-head disposable PostgreSQL replay, schema/ACL checks, and rollback verification pass.
- `SUPERSEDED` decisions #1 and #21 are supported by the legacy archive README and `tests/contracts/staging-p0-http-manual-gate-contract.test.mjs`; legacy Tenant A/B workflow and password-grant runner are explicitly retired. Current P01-P09 acceptance uses role identities and read-only probes.
- Canonical domain ownership is not finalized by this report. Ownership adjudication is a separate decision from blob disposition.
- No `KEEP` or `DROP` was assigned: every source occurrence has an identified preserved or replacement path in the current tree.
