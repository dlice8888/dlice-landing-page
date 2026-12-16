# PR file-level provenance — initial verified slice #71–#103

Generated 2026-12-17 from GitHub file content at the exact PR head SHA (or base SHA for a deletion). Blob values are Git blob SHA-1 returned by GitHub; byte counts are exact content lengths. This is an incremental evidence ledger, **not** the completed #71–#344 manifest.

## PR disposition and owner findings

| PR | Base / head | State | Canonical disposition |
|---|---|---|---|
| #71 | `010fd39b37717d0c29a4f123e94a22ff02eae036` → `d8bc78dcb4ff1c86ca3207cf608d57785a00b765` | open, unmerged | Historical tenant-fixture/authz candidate. Keep as provenance only pending comparison with later merged tenant-isolation owner changes; do not merge stale branch. |
| #72 | same historical base → `3b5012104ec29201c80127549c7d742b54221192` | merged | Canonical owner for trusted-push staging auth-probe restriction and its contract tests. |
| #73 | `8d74dbda81eb483a26d779b782fd4b37e12af770` → `48f43c12a3095a423a4f90cc19ca05a9675880ef` | closed, unmerged | Large branch-cleanup snapshot (100+ paths) and migration-heavy inherited envelope. Not a canonical owner; full path/blob disposition still pending. |
| #74 | `8d74dbda81eb483a26d779b782fd4b37e12af770` → `4a13e70ce29e3fe117b6b6e7705089fa4241298a` | closed, unmerged | Staging branch snapshot. Treat as inherited snapshot, not a feature owner. Per-file tree comparison still pending. |
| #75 | `aed2733f62506ed87a5040a48f479753fdafe1b1` → `ca41701e1001a7c32df421b196ccad052c3a4384` | merged | Canonical owner for tenant-scoped permissions / initial isolation contracts. Later PRs #81/#91 own subsequent test/probe deltas, not the original implementation. |
| #76 | same base → `2e3a08605af0b6625bb9df2996bc574d3c60d23c` | closed, unmerged | Superseded for Command Center runtime by #103. Its migration and SQL test are byte-identical to #103's canonical sources; do not port or execute the #76 timestamped migration. |
| #103 | `1e256ac7b38a5a4a97c0267138875016224b9a97` → `1927f2e053d0c7622d5599d7c3929731cef27b5b` | merged | Canonical owner for Command Center runtime, migration and SQL contract. |

## Exact file evidence

Format: PR | path | blob SHA | bytes | disposition.

### PR #71 — exact head file blobs

| Path | Blob SHA | Bytes |
|---|---|---:|
| `.github/workflows/staging-runtime-tenant-isolation.yml` | `d1c01fa3e4422b733c13bf02ffad734293af3652` | 2,591 |
| `.github/workflows/tenant-isolation-static.yml` | `e58732b34a4bf37b9104e3e4d2af547e3f71d2db` | 1,268 |
| `docs/runbooks/staging-tenant-b-owner-bootstrap.md` | `0c354f7ca2bc8dc86dffe4a46e976520b4a0525b` | 4,779 |
| `scripts/staging-release-contract-tests.mjs` | `53bd13db7ae878b228321381ef4d4de98b84cfa8` | 11,348 |
| `supabase/functions/dlice-orders/index.ts` | `358adcdcf8612bbdc64fa37f5feaa43b86335eb9` | 216,852 |
| `supabase/migrations/20261108090000_atomic_tenant_audit_operations.sql` | `d33f0bda2fa0ebd1ec58a8884e307d6ecfaf298d` | 12,167 |
| `tests/runtime/dlice-tenant-jwt-isolation.mjs` | `c68b2b20de4b20d9e653d13ad140f92d41841321` | 10,551 |
| `tests/security/tenant-b-owner-bootstrap-static.mjs` | `65428ecea9fb9d6ec59cb66af947d593420156f4` | 8,433 |

### PR #72 — exact head file blobs

| Path | Blob SHA | Bytes |
|---|---|---:|
| `.github/workflows/quality-checks.yml` | `c66bc06bf9823b9f30cd60c42d772825c6202163` | 2,167 |
| `.github/workflows/staging-auth-tenant-negative.yml` | `a5eb3abcc7457e4d9c62500d43ae2ac385735095` | 1,215 |
| `tests/contracts/staging-secret-workflow-contract.test.mjs` | `6677b55cec15c91bb2cd6dde4911027af0b1361c` | 673 |

### PR #75 — exact head file blobs (deleted path fetched from exact base)

| Path | Blob SHA | Bytes | Status |
|---|---|---:|---|
| `.github/workflows/quality-checks.yml` | `532bfd1e123de861d1b68fd6e131037b395379b5` | 2,987 | head |
| `.github/workflows/staging-runtime-tenant-isolation.yml` | `7198b59eb44ecdfdba3e1fb924051bb852763ce0` | 2,240 | deleted in PR; base blob |
| `.github/workflows/staging-tenant-isolation-acceptance.yml` | `4207bdbbe1c5188660ec0d9393c4d47cfdf44ada` | 4,913 | head |
| `docs/PR_DEPENDENCY_GRAPH.md` | `08f0db554c535c1090a19e883a73aa626a5f0625` | 13,305 | head |
| `docs/PR_RECONCILIATION_FINAL_REPORT.md` | `0a25b0b09d43b32cf2402f5a8a00bec7d68c85f8` | 22,605 | head |
| `docs/PR_RECONCILIATION_MASTER.md` | `575b181b2136b8b6879c6251af575c9b38d4489c` | 23,941 | head |
| `docs/STAGING_RELEASE_CHECKLIST.md` | `1205d1fc1a36788178a6b14e859569d4406f873a` | 9,692 | head |
| `docs/release/administrator-action-required.md` | `729befbc655972df4bfc335ec5938ed45f875b48` | 3,287 | head |
| `docs/release/operational-e2e-acceptance.md` | `7eb58ade6a6249e7d2b207bd92ce40228b013f1c` | 1,676 | head |
| `docs/release/performance-assessment.md` | `6baf5c92a7be9764a760b25f477efe1547d9aad5` | 1,018 | head |
| `docs/release/pr-75-integration-report.md` | `ac6bc88bcfffe981383b2131b0630fc168191968` | 3,674 | head |
| `docs/release/pr-76-78-migration-acceptance.md` | `abc4c2bab3cfaf43e617abe77aba771cc03e22b8` | 2,683 | head |
| `docs/release/production-readiness-assessment.md` | `e967ace2e30ab6ce963ffea8080a05f593bfa7bb` | 2,186 | head |
| `docs/release/release-evidence-index.md` | `e3e91cb65c338a82cb33a0a11cd744d27782dcff` | 3,509 | head |
| `docs/release/security-assessment.md` | `a93565e12baf73c7fa0bf2eb64b1bed75d417315` | 2,423 | head |
| `docs/release/staging-baseline.md` | `2ac1e602e7aad73e0f4c2792034904bb17aac598` | 3,286 | head |
| `docs/release/staging-configuration-report.md` | `9fd5408e7a6dc974256cdcc3855dde82ddb62a03` | 4,201 | head |
| `docs/release/staging-owner-authorization.md` | `b26ccca4b78b4621a29e61f147f73755bf181297` | 2,974 | head |
| `docs/release/tenant-isolation-acceptance.md` | `c41c3c13599cb70b4add45d5c74ad83a21037564` | 4,162 | head |
| `scripts/staging-release-contract-tests.mjs` | `1e17fb7bb2ca2a0458fa22a8666997022a7c33b7` | 11,196 | head |
| `supabase/functions/dlice-orders/index.ts` | `b9a4153ce298305406527d0e03846e545bd0806c` | 215,782 | head |
| `supabase/functions/dlice-orders/tenant-permissions.ts` | `6e657c98be1cb2fb166f73f61beb9f5923195416` | 2,783 | head |
| `supabase/functions/dlice-orders/tenant-permissions_test.ts` | `93af1522dca0b52cdb7d5a4aac9752dd7fa04eec` | 4,183 | head |
| `tests/contracts/public-tenant-routing-gate-contract.test.mjs` | `d3f836eede960a68fe75a91190d18236fc2abeef` | 1,618 | head |
| `tests/contracts/tenant-refund-scope-contract.test.mjs` | `3f10663ebac189da5d9cfdf7cef7dcadda713de8` | 5,006 | head |
| `tests/contracts/tenant-runtime-probe-contract.test.mjs` | `fe99e8325e7c2f9c2286b7423399f17315fc2542` | 7,159 | head |
| `tests/contracts/tenant-service-role-scope-contract.test.mjs` | `ae565858288fa8ea9bb6c20fb0d7adc717f559f5` | 3,170 | head |
| `tests/runtime/dlice-tenant-jwt-isolation.mjs` | `707df0556bcc7a9de6ca1774501f83386e078730` | 28,587 | head |

### PR #76 versus canonical owner PR #103 — duplicate and supersession proof

| File | #76 blob | #103 blob | Bytes | Result |
|---|---|---|---:|---|
| `supabase/migrations/20261114110000_command_center_summary.sql` vs `supabase/migrations/20261120110000_command_center_summary.sql` | `920955e894434941d9d80b01870dfcdba8c42bc3` | `920955e894434941d9d80b01870dfcdba8c42bc3` | 5,384 | exact byte-identical SQL; #103 is sole executable source |
| `supabase/tests/command_center_summary.test.sql` | `c11a2dd98edb55500182ff0da4394ca2dc497a2c` | `c11a2dd98edb55500182ff0da4394ca2dc497a2c` | 2,023 | exact byte-identical test |
| `.github/workflows/quality-checks.yml` | `c8c514b6904dc001a8844ee63815a1cb27b0de9e` | `09732ca1442bb5df22f1b841542137a2de053dc4` | — | evolved; #103 owner |
| `docs/STAGING_RELEASE_CHECKLIST.md` | `48e9c1f337fdda029f0266d9664192f845f85b82` | `18924ed5b448197d8f55218097882a9d7c160ce0` | — | evolved; #103 owner |
| `erp.html` | `d69b32ce55f5ad174170b7181e38762c9a5ca3d7` | `2c48110a03a8ac8943830f25b9f112a28c13d20e` | — | evolved; #103 owner |
| `supabase/functions/dlice-orders/index.ts` | `33a0e1e06b15015833ba51e477c196eebec0b746` | `a3e048da87b5e901a08abda977ae71b4d36b24d8` | — | evolved; #103 owner |
| `tests/contracts/command-center-contract.test.mjs` | `404fc04ff9557dda0d67ca4dd5b9bddde808c8a1` | `25042442cd7d71a5993574976ab31d8fc22449dd` | — | evolved; #103 owner |

PR #76's additional `docs/implementation/PRD-50-PERCENT-EXECUTION-REPORT.md` and its disposable replay workflow are unique to the closed candidate and are not runtime owners. They remain historical provenance only; no separate runtime port is justified by the evidence gathered here.

## SQL provenance note

The #71 migration source is a distinct tenant-audit operations migration and is not declared duplicate by this slice. The #76 Command Center SQL is proven duplicate by exact Git blob identity; #103 owns the one executable source. This slice does not establish duplicate status for other migrations outside the listed PRs.

## Remaining scope

- #73 and #74 still require per-path base/head blob extraction and inherited-branch disposition.
- #77–#102, #104–#344 still require the same per-file path/blob/SQL review.
- Stacked PR parent ownership and PR supersession require crosswalk by path + exact blob, followed by SQL semantic comparison where blob differs.
- Do not interpret this partial ledger as completion of the full 18-domain canonical manifest.


## PR #343 / #285 / #349 — Admin default ACL migration consolidation

| Source | Path | Blob SHA | Bytes | Disposition |
|---|---|---|---:|---|
| #285 | `supabase/migrations/20261212210000_admin_revoke_public_default_table_sequence_privileges.sql` | `455002d798836ea6c1711e82e048cbe873086b0b` | 570 | Earlier source |
| #343 | `supabase/migrations/20261216110000_admin_default_table_sequence_acl_hardening.sql` | `874f366c23f9769795d9d160323c2a0cd664b24c` | 691 | Exact duplicate of #349 source; not merged |
| #349 | `supabase/migrations/20261216193020_admin_default_table_sequence_acl_hardening.sql` | `874f366c23f9769795d9d160323c2a0cd664b24c` | 691 | Canonical executable source; merged and applied |

The #285 and #343 SQL bodies are not byte-identical, but their SQL after stripping comments and normalizing whitespace/case is identical. Both revoke PostgreSQL default TABLE and SEQUENCE privileges from PUBLIC, anon and authenticated in public schema. #343 adds explanatory comments and explicitly documents preserving service_role defaults. The canonical #349 source is byte-identical to #343 and is the one executable migration; do not replay #285 or #343 as separate migrations.

The #343 test `supabase/tests/admin_default_table_sequence_acl.test.sql` (blob `18c5ace0cbcc038042971004cd07d0bdbe8ec12a`, 1,606 bytes) is a strict assertion superset of #285's `supabase/tests/default_table_sequence_acl.test.sql` (blob `d953701f69bab5d9d1c3d1da17ab6ff56c28c5bcf0`, 911 bytes): it adds explicit assertions that default TABLE and SEQUENCE privileges preserve service_role grants. That test delta is unique and is not present in #349's merged file list. It is a candidate test-only port, subject to current Staging CI/replay; no SQL migration is needed for it.

## #351 and Order migration filename parity

PR #351 is now merged. Exact-head workflows on `856e1c45b45d020d39335085e473d1f573e36729` all succeeded, including disposable PostgreSQL migration replay. The QA provisioning workflow's overall run succeeded only because its contract-tests job passed; its `provision-qa-finance-controller` job was `skipped`. Four Order migration source paths now match the four applied Staging history versions via PR #351's byte-preserving filename renames. PR #352 adds current Order E6 evidence and records the remaining acceptance gates.


### PR #343 test source presence check

The stronger #343 test file `supabase/tests/admin_default_table_sequence_acl.test.sql` is already present on current Staging with the exact #343 blob `18c5ace0cbcc038042971004cd07d0bdbe8ec12a` (1,606 bytes). Therefore it does not require a separate test-only port. The test source has four pgTAP assertions, including explicit preservation of service_role default TABLE and SEQUENCE grants. The #343 migration itself remains superseded by the byte-identical #349 source and is not a second executable migration.


## PR #73 / #74 — inherited staging snapshot and 52-migration file disposition

PR #73 has 126 changed paths, including 45 migration paths. PR #74 has 162 changed paths, including 52 migration paths. Comparing exact heads #74 (`4a13e70ce29e3fe117b6b6e7705089fa4241298a`) and #73 (`48f43c12a3095a423a4f90cc19ca05a9675880ef`) reports #73 as 61 commits behind and 2 commits ahead; the ahead-only diff consists of seven branch-cleanup documentation paths. Thus #73 is an older inherited branch snapshot with a cleanup/audit overlay, not a second runtime/migration owner. The 45 migration paths in #73 have not yet each been independently blob-compared against #74; the 52-migration table below is exact for #74 and current Staging.

For #74's 52 migration paths, 48 are present in current Staging at the same path and exact blob. Four old source paths were normalized to current executable source paths:
- `20261119160000_revoke_default_public_function_execute.sql` → `20261119182606_revoke_default_public_function_execute.sql`: exact blob preserved.
- `20261120110000_command_center_summary.sql` → `20261124121026_command_center_summary.sql`: exact blob preserved; canonical feature owner #103, source version normalization #141.
- `20261120100000_atomic_owner_and_tenant_bootstrap.sql` → `20261124121018_atomic_owner_and_tenant_bootstrap.sql`: #138 hardens the role claim check from `auth.role()` to `auth.jwt()->>'role'`; current source is exact #138 blob.
- `20261120120000_atomic_branch_checklist_audit.sql` → `20261124121032_atomic_branch_checklist_audit.sql`: #138's hardened source is current canonical content; old #74 blob is not reused as executable SQL.

### Exact PR #74 migration source blobs

| PR #74 source path | PR #74 blob SHA | Bytes | Current canonical path / disposition |
|---|---|---:|---|
| `20261017183506_initial_dlice_ordering_schema.sql` | `4e3845519222a225503a8671d6b10f63327feb83` | 8,679 | same path/blob |
| `20261017183509_index_ordering_foreign_keys.sql` | `7069c9f2034c3838977afd8d442392667f711a90` | 961 | same path/blob |
| `20261017183535_atomic_checkout_and_private_payment_proofs.sql` | `d6c88a9ce8fb7bc3ff4a3b081654a0ccf09d7bbf` | 6,040 | same path/blob |
| `20261017183537_seed_dlice_catalog.sql` | `be2610386c29ec49f0f244cdd7cc43be942d12dd` | 651 | same path/blob |
| `20261017183540_admin_role_permissions.sql` | `271797e37de639e8d9a116979a99e1adaf7ae881` | 627 | same path/blob |
| `20261017183542_product_catalog_storage.sql` | `cb17e408a5e50a18faf3fdb78492551a909d62ab` | 2,258 | same path/blob |
| `20261017184921_admin_username_accounts.sql` | `8e635e90a8aeef6991d0dbc56fdbdc9d25936a60` | 471 | same path/blob |
| `20261017205317_receipt_payment_notification_gates.sql` | `46a4224559d6b86d2c77549aea79ddafd56ba046` | 5,099 | same path/blob |
| `20261017205718_payment_assets_and_settings_seed.sql` | `b3f662993cc098ee6499d5485b9ce7511dfc7648` | 519 | same path/blob |
| `20261019183939_add_free_rate_limiting.sql` | `d790435727b89da257eeddd5ea00c6b507cd2a4d` | 2,355 | same path/blob |
| `20261019184047_add_privacy_preserving_funnel_metrics.sql` | `6191d03f50b4834834c94a9e1f8bd5327e80d662` | 1,607 | same path/blob |
| `20261019185240_atomic_payment_verification.sql` | `28e4d8e0cbfd650deb55a62da3815b04f36bb821` | 2,527 | same path/blob |
| `20261019185629_atomic_operational_status_changes.sql` | `af8259a093d1d312742df8169f97cad8ae43aa9e` | 2,266 | same path/blob |
| `20261020160307_lock_internal_table_rls.sql` | `a4abf5f1226be379f19ffb402db6c82a3e57f6d3` | 3,687 | same path/blob |
| `20261020171825_safe_operational_retention_and_rpc_acl.sql` | `0a0a2fe8a72f696fc42f9b2ed25b054dd2b4cd56` | 1,561 | same path/blob |
| `20261020185740_align_product_copy_and_prices.sql` | `de0e6d18c2f8605a3e7302eeb23b4a5dac915d81` | 1,633 | same path/blob |
| `20261020193327_multi_branch_pos_erp_foundation.sql` | `b5c6bb6b65aa49aad2ac28b42a3839ec01e88436` | 20,531 | same path/blob |
| `20261020193920_index_erp_foreign_keys.sql` | `0dde14b4d5c457093edb78f1d05558b4d0c8c1aa` | 1,807 | same path/blob |
| `20261020194817_order_fulfillment_production_finance_controls.sql` | `ce0e70333e4de5cecd8eed68533969f81f1e91e3` | 13,214 | same path/blob |
| `20261020195004_atomic_purchase_receiving_and_production_consumption.sql` | `fa1ae70ed73611c1dedf8d4c13d1d925df6aa166` | 8,668 | same path/blob |
| `20261020201601_branch_routed_online_checkout_capacity.sql` | `3ec84618244306ed5097409769872288c096867b` | 6,844 | same path/blob |
| `20261020201654_finance_refund_settlement_and_period_guards.sql` | `688249d534bbd795739c744f9add490d0775690c` | 4,095 | same path/blob |
| `20261020201715_branch_capacity_on_order_edits.sql` | `0f865eb7a98ab17181f4c64028065a8203adbc70` | 5,301 | same path/blob |
| `20261020201812_atomic_payment_settlement_matching.sql` | `0c3346e1c736e9e7c747463975037db9fe50d070` | 2,735 | same path/blob |
| `20261020202158_immutable_final_refund_records.sql` | `1f2b98779e24f744fba05bc7de4d8d719a4b7477` | 2,360 | same path/blob |
| `20261020202449_settlement_match_only_paid_payments.sql` | `ce7b3ef09a6bf2d101f11249048e3e9aed54c2ad` | 2,747 | same path/blob |
| `20261020202805_refund_guard_all_updates.sql` | `f306122c8b67f7fe0dbe623de970a541bf6ddc8d` | 284 | same path/blob |
| `20261020202830_atomic_recipe_version_activation.sql` | `a24065edc9e7f15d7e70ad48c75e4b2fc1deed5a` | 1,439 | same path/blob |
| `20261020202841_deterministic_production_stock_lock_order.sql` | `2a1db436ca7b1415ce062873975f37398d9dbff8` | 4,210 | same path/blob |
| `20261021150339_deny_direct_client_access_on_internal_tables.sql` | `0b66980e2fded9b04bc4ce99bb80de7f87e84996` | 2,162 | same path/blob |
| `20261021151246_branch_timezone_checkout_cutoff.sql` | `7df15f5295304fb33a6b03ad2766b4f0e65e7835` | 7,063 | same path/blob |
| `20261021151524_index_remaining_erp_foreign_keys.sql` | `6a71ecbe6dd5f5444d06934340495a678739758b` | 3,864 | same path/blob |
| `20261021182634_branch_operation_checklists.sql` | `cefba7e4f32d581aaf9bbddc31e3d46ce9cfb6c1` | 2,073 | same path/blob |
| `20261022124132_stock_transfers_and_counts.sql` | `3a7e31b55d109d2fc53f5346c09a61d7fc0d36f4` | 18,640 | same path/blob |
| `20261022130135_stock_transfer_approval_pick_reconcile.sql` | `dbf1ceab58d41f7f2c6a110acd4a2037a6c307f8` | 6,697 | same path/blob |
| `20261022140302_add_missing_fk_supporting_indexes.sql` | `bf3fa4bd0f0709156a44a60a9184a5b0742adefa` | 1,002 | same path/blob; restored by #88 |
| `20261023003006_revoke_direct_client_access_stock_workflows.sql` | `1a2f93f560b35d1cf66632748ff1d6ed1f5d7852` | 353 | same path/blob |
| `20261023160257_purchase_requisitions.sql` | `1841aa7c879444f1fe980a18cc9c9dae5f946aa3` | 11,669 | same path/blob |
| `20261023160440_purchase_requisition_conversion_index.sql` | `1c3063d0d4221c99e620ff425e8e150a47ad875e` | 264 | same path/blob |
| `20261023175347_kitchen_kds_idempotency_modifiers.sql` | `2c7bca9a98c99463e838d8011912e256c64afdb7` | 26,781 | same path/blob |
| `20261023175514_tenant_branch_platform_foundation.sql` | `4df7c93aa13538b80bacf4f5ae86cbde71369960` | 16,186 | same path/blob |
| `20261023175946_tenant_branch_integrity_constraints.sql` | `9fda93c40b3326c5a7b26df94a8f9ad7fe267a4e` | 2,811 | same path/blob |
| `20261023180455_kds_pos_deferred_dispatch.sql` | `9038001cdbcb354d4db9b0e1e64405d63e2487ff` | 463 | same path/blob |
| `20261025115812_fix_pos_idempotency_digest_schema.sql` | `0057f56ed38d8f3949faf5bcfb005d2062d6835e` | 10,201 | same path/blob |
| `20261027112330_explicit_deny_policies_server_only_tables.sql` | `1d94405da9e4d68f1e758c46435f97c9e7ce8d9f` | 6,536 | same path/blob |
| `20261027140145_revoke_client_execute_on_trigger_only_functions.sql` | `05de44f74943065ee52bcb19780f8b3c071bc9e8` | 535 | same path/blob |
| `20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql` | `1ccd71f1df67eccae42e43e260fe601e9e8c36a5` | 1,388 | same path/blob |
| `20261119155309_add_branch_worker_profile_role.sql` | `0fe9ebcf658b5161e79fa786ad698cd20669d111` | 716 | same path/blob |
| `20261119160000_revoke_default_public_function_execute.sql` | `c5dfaa8d7fc84e9b827e29b020715345ceb04994` | 997 | renamed to `20261119182606_revoke_default_public_function_execute.sql`; exact blob |
| `20261120100000_atomic_owner_and_tenant_bootstrap.sql` | `65bde11dcfad9af4fc0fe9d60fda114c3ca78cff` | 4,341 | superseded by #138 source `20261124121018_atomic_owner_and_tenant_bootstrap.sql`, blob `a1a47ed164d5478f949aaf4bc5c5dfcd3b355f73` |
| `20261120110000_command_center_summary.sql` | `920955e894434941d9d80b01870dfcdba8c42bc3` | 5,384 | renamed to `20261124121026_command_center_summary.sql`; exact blob |
| `20261120120000_atomic_branch_checklist_audit.sql` | `c96043d101f3ac7876b8de44c91bec7761522df4` | 8,993 | superseded by #138 source `20261124121032_atomic_branch_checklist_audit.sql`, blob `c81e640e260803ce1961d2ecbbf59f8f0c3623a0` |

This establishes the SQL-source mapping for the 52 migration paths in the #74 snapshot. It does not mean every old timestamped file should be replayed: the four listed renamed/superseded sources are historical provenance, and only the current canonical path/version is executable.


### PR #73 — seven cleanup/audit overlay files (exact head blobs)

| Path | Blob SHA | Bytes |
|---|---|---:|
| `docs/audit/BRANCH_CLEANUP_EXECUTION_LOG.md` | `b9c4639757e75846763d569abffb43e62f6dd1f0` | 2,197 |
| `docs/audit/BRANCH_CLEANUP_FINAL_REPORT.md` | `f484361302ccb5fc7d9cc9455db36b0f6343354d` | 21,272 |
| `docs/audit/BRANCH_DELETION_ALLOWLIST.md` | `55fb20bba078dedde133fd128914fd3b7b6aeb75` | 1,954 |
| `docs/audit/BRANCH_INVENTORY.md` | `2f846f3716a5a87d5e28ebfb001fced828b30298` | 31,893 |
| `docs/audit/BRANCH_RECONCILIATION.md` | `49db7418c6cb505f2089cf339faf970a97545af6` | 48,716 |
| `docs/audit/REPOSITORY_PROTECTION_AUDIT.md` | `2068f31e5d96653c7f2f6560b0631c1f70c23307` | 2,596 |
| `docs/audit/STAGING_MIGRATION_RECONCILIATION.md` | `24040f793a6644b0751fc02e0f24ca6562ee1be6` | 11,797 |


## PR #77–#79, #86/#90/#98 — stacked migration duplicates and branch snapshots

| PR | Source path | Blob SHA | Bytes | Canonical disposition |
|---|---|---|---:|---|
| #77 | `supabase/migrations/20261114120000_atomic_branch_checklist_audit.sql` | `c96043d101f3ac7876b8de44c91bec7761522df4` | 8,993 | Exact duplicate of #105 source; later hardened by #138 and normalized by #141 to current `20261124121032` source. |
| #78 | `supabase/migrations/20261114150000_atomic_owner_and_tenant_bootstrap.sql` | `65bde11dcfad9af4fc0fe9d60fda114c3ca78cff` | 4,341 | Exact duplicate of #102 source; later hardened by #138 and normalized by #141 to current `20261124121018` source. |
| #86 | `supabase/migrations/20261118190000_add_branch_worker_profile_role.sql` | `a19bdf2be614ae035e423351036ffaf48abd5e57` | 714 | Exact duplicate of #90 source; source-only candidate. |
| #90 | `supabase/migrations/20261118190000_add_branch_worker_profile_role.sql` | `a19bdf2be614ae035e423351036ffaf48abd5e57` | 714 | Same behavior/blob as #86; #98 is the normalized applied source. |
| #98 | `supabase/migrations/20261119155309_add_branch_worker_profile_role.sql` | `0fe9ebcf658b5161e79fa786ad698cd20669d111` | 716 | Canonical applied source; SQL statements are identical to #86/#90 after comments are removed; timestamp/provenance comments differ. |

PR #79 is closed unmerged. Its exact head `8f31f6d201e7bcda0041dfcda8e6123a42b6ba14` is 35 commits behind PR #74 head `4a13e70ce29e3fe117b6b6e7705089fa4241298a` with no ahead commits. It is an older inherited snapshot, not a unique feature owner. Its 126-path snapshot and migration files are superseded by the later Staging snapshot; do not port the branch wholesale.

The #77/#78 exact blob comparisons show that the same branch-checklist and Owner-bootstrap SQL behaviors recur under different historical filenames. #138 is the hardened behavior source and #141 provides the normalized Staging migration versions; only the normalized current sources remain executable. The #86/#90/#98 sequence similarly resolves to one applied branch-worker profile migration.


## PR #88/#94/#99/#102/#103/#105/#138/#141 — migration owner chain

| Canonical behavior | Owner / normalization PR | Source blob | Bytes | Final executable Staging source |
|---|---|---|---:|---|
| Restore applied FK-supporting index migration | #88 | `bf3fa4bd0f0709156a44a60a9184a5b0742adefa` | 1,002 | `20261022140302_add_missing_fk_supporting_indexes.sql`; exact same blob on Staging. |
| Revoke client EXECUTE on stock workflow RPCs | #94 | `1ccd71f1df67eccae42e43e260fe601e9e8c36a5` | 1,388 | `20261118165519_20261118193000_revoke_public_stock_workflow_rpc_execute.sql`; exact same blob on Staging. |
| Revoke default public function EXECUTE | #99 | `c5dfaa8d7fc84e9b827e29b020715345ceb04994` | 997 | `20261119182606_revoke_default_public_function_execute.sql`; exact blob preserved after version-prefix normalization. |
| Atomic Owner/tenant bootstrap initial version | #102, then hardened by #138 | #102 `65bde11dcfad9af4fc0fe9d60fda114c3ca78cff` (4,341 bytes); #138 `a1a47ed164d5478f949aaf4bc5c5dfcd3b355f73` (4,365 bytes) | — | `20261124121018_atomic_owner_and_tenant_bootstrap.sql`; #138 hardened the service-role JWT claim check; #141 normalized applied version. |
| Executive Command Center summary | #103, normalized by #141 | `920955e894434941d9d80b01870dfcdba8c42bc3` | 5,384 | `20261124121026_command_center_summary.sql`; exact blob preserved from #103. |
| Atomic Branch checklist audit initial version | #105, hardened by #138 | #105 `c96043d101f3ac7876b8de44c91bec7761522df4` (8,993 bytes); #138 `c81e640e260803ce1961d2ecbbf59f8f0c3623a0` (9,005 bytes) | — | `20261124121032_atomic_branch_checklist_audit.sql`; #138 hardened the SQL; #141 normalized applied version. |

PR #141 is the version-parity normalization owner for the three canonical sources above. It changes source filenames to the already-applied Staging history versions; it does not introduce a second execution of those SQL statements. The migration replay must use the normalized sources once, and migration history must not be edited manually.


### PR #106 — default function EXECUTE migration version normalization

| Path | Blob SHA | Bytes | Disposition |
|---|---|---:|---|
| `supabase/migrations/20261119182606_revoke_default_public_function_execute.sql` | `c5dfaa8d7fc84e9b827e29b020715345ceb04994` | 997 | Exact blob from #99 source, now canonical filename/version on Staging. |
| `tests/contracts/default-function-acl-contract.test.mjs` | `4a325e16bd1b150e840bf70ad7d3b3c7ae12e921` | 1,528 | Contract test source owned by #106 parity correction. |

PR #101's patch contains only a workflow quality-check change; it does not introduce a second FK-index migration. The exact FK-index source restoration is #88's blob `bf3fa4bd0f0709156a44a60a9184a5b0742adefa`, present in Staging.


## PR #109/#111/#112 — additional security and OIDC migration provenance

| PR | Original source path | Original blob | Current source / disposition |
|---|---|---|---|
| #109 | `20261120130000_enforce_same_tenant_stock_transfers.sql` | `17141395c6dde1a4ae56d6b5784740ebea115451` (2,988 bytes) | Exact blob at `20261124121046_enforce_same_tenant_stock_transfers.sql`; included in #141 normalized source set. |
| #111 | `20261120140000_staging_machine_session_issuance_audit.sql` | `dab97952c1b1818c64c00b62fb0535b1894b27b8` (912 bytes) | Same blob as later #321 source `20261216005000_staging_machine_session_issuance_audit.sql`; not in current Staging history, and its timestamp is older than the current migration head. OIDC broker candidate remains unmerged/stale. |
| #112 | `20261120125000_harden_owner_metadata_boolean.sql` | `5b9d0374288ee309c0b24b486e719508af4fd14c` (13,547 bytes) | Exact blob at `20261124121039_harden_owner_metadata_boolean.sql`; current Staging history version `20261124121039`, normalized by #141. |

The live Staging function definitions confirm the #112 migration's JSON-boolean Owner metadata checks and service-role JWT checks are present. The #109 same-tenant transfer trigger source is byte-identical at the normalized #141 path. #111's OIDC audit table is not applied; do not attempt to apply its stale timestamp or merge the stale branch without a forward-only rebase and current-head replay.


## PR #120–#127 — admin audit, indexes and Order payment candidates

### Applied migration owner chain

| Source PR | Original source path | Original blob | Current canonical Staging source | Disposition |
|---|---|---|---|---|
| #120 | `20261121100000_atomic_admin_permission_audit.sql` | `947419c220a5f1e2d9160026a9862709c03fcb1b` (2,911 bytes) | `20261124121053_atomic_admin_permission_audit.sql`, blob `e76e52d4270e0a828212ad1e4e67f28f4463c5d2` (2,923 bytes) | SQL hardening: `auth.role()` replaced with JWT role claim. |
| #120 | `20261121130000_atomic_tenant_invite_lifecycle.sql` | `7727e2bfb02763b678cb770574b5c7d5c9235aa8` (9,448 bytes) | `20261124121105_atomic_tenant_invite_lifecycle.sql`, blob `faa9bca2661ac8cb4c5e83710c3b3a5fd7864cbc` (9,472 bytes) | SQL hardening: service-role JWT role check. |
| #120 | `20261121160000_atomic_admin_profile_mutation_audit.sql` | `ed0d852eba179bd5e27ed63215d63873011620b2` (12,457 bytes) | `20261124121118_atomic_admin_profile_mutation_audit.sql`, blob `8bacc8423278dba80bcb287913e228df1669898a` (12,517 bytes) | SQL hardening: service-role JWT role check. |
| #120 | `20261121170000_atomic_branch_assignment_audit.sql` | `332ec3cc0bafd3a1d058d6749a079a3667e298bb` (5,427 bytes) | `20261124121124_atomic_branch_assignment_audit.sql`, blob `6e59dae7adeb961ba5a2925a30df8a4890602d81` (5,439 bytes) | SQL hardening: service-role JWT role check. |
| #122 | `20261121120000_add_fk_covering_indexes.sql` | `218db345468c9e26fa67966b5261cc4803f28cd4` (3,088 bytes) | `20261124121059_add_fk_covering_indexes.sql`, same blob | Exact-byte rename. |
| #122 | `20261121153000_remove_redundant_zero_scan_indexes.sql` | `51dd306c3da674326bf12ef1b0edec5f13ab7963` (335 bytes) | `20261124121111_remove_redundant_zero_scan_indexes.sql`, same blob | Exact-byte rename. |

#141 is the normalized source/version owner for these applied migration versions. The four #120 sources were not merely renamed: their service-role authorization check was hardened to use `(auth.jwt() ->> 'role')`. #122's two index sources were exact-byte renames.

### Order checkout/idempotency candidates

| PR | Source path | Blob SHA | Bytes | Disposition |
|---|---|---|---:|---|
| #123 | `20261121135000_atomic_online_order_idempotency.sql` | `71845d67ccae7617b99bd903468ab27264da77d3` | 9,612 | Open, not applied; superseded by current Order owner migration below. |
| #350 | `20261216133000_atomic_online_order_idempotency_forward.sql` | `df18ffdf417425f37d3e8fe3717487b2634f8dc0` | 13,206 | Canonical applied Order idempotency source; different SQL. Adds server-resolved price and immutable price snapshot logic alongside idempotency; current Staging history version is `20261216194411`. |

The #123 and #350 SQL are not byte-identical or whitespace-normalized equivalents. #350 is the current canonical forward migration and must remain the only executable idempotency source; #123 must not be replayed as a second implementation.

### Unapplied payment lifecycle candidates

| PR | Source path | Blob SHA | Bytes | Current Staging |
|---|---|---|---:|---|
| #125/#127 | `20261121140000_order_expiry_payment_lifecycle.sql` | `c1d1de05b61055a0003a889d70b5e41a298caffd` | 16,245 | Not present / no matching migration history row |
| #127 | `20261121150000_atomic_customer_payment_proof.sql` | `348ddfe767fd454ca45174432682e6197f0c619c` | 6,694 | Not present / no matching migration history row |
| #127 | `20261121180000_supersede_stale_payment_attempts.sql` | `eb18d4a92e3474f6a5598e94caf9a805c0ff4073` | 7,228 | Not present / no matching migration history row |

#125 and #127 contain the exact same order-expiry migration blob. #127 remains open with two additional unique payment-proof / stale-attempt sources. Those sources have not been proven superseded by the currently applied migration history. Keep them as explicit unapplied candidates pending a current-head dependency review and disposable replay; do not silently count them as implemented.


## PR #141 — exact canonical migration source set on current Staging

All 12 migration files from PR #141 were fetched independently at both the PR head and current `staging` branch. Every path has the same blob SHA and byte count at both refs.

| Canonical current Staging path | Blob SHA | Bytes |
|---|---|---:|
| `20261124121018_atomic_owner_and_tenant_bootstrap.sql` | `a1a47ed164d5478f949aaf4bc5c5dfcd3b355f73` | 4,365 |
| `20261124121026_command_center_summary.sql` | `920955e894434941d9d80b01870dfcdba8c42bc3` | 5,384 |
| `20261124121032_atomic_branch_checklist_audit.sql` | `c81e640e260803ce1961d2ecbbf59f8f0c3623a0` | 9,005 |
| `20261124121039_harden_owner_metadata_boolean.sql` | `5b9d0374288ee309c0b24b486e719508af4fd14c` | 13,547 |
| `20261124121046_enforce_same_tenant_stock_transfers.sql` | `17141395c6dde1a4ae56d6b5784740ebea115451` | 2,988 |
| `20261124121053_atomic_admin_permission_audit.sql` | `e76e52d4270e0a828212ad1e4e67f28f4463c5d2` | 2,923 |
| `20261124121059_add_fk_covering_indexes.sql` | `218db345468c9e26fa67966b5261cc4803f28cd4` | 3,088 |
| `20261124121105_atomic_tenant_invite_lifecycle.sql` | `faa9bca2661ac8cb4c5e83710c3b3a5fd7864cbc` | 9,472 |
| `20261124121111_remove_redundant_zero_scan_indexes.sql` | `51dd306c3da674326bf12ef1b0edec5f13ab7963` | 335 |
| `20261124121118_atomic_admin_profile_mutation_audit.sql` | `8bacc8423278dba80bcb287913e228df1669898a` | 12,517 |
| `20261124121124_atomic_branch_assignment_audit.sql` | `6e59dae7adeb961ba5a2925a30df8a4890602d81` | 5,439 |
| `20261124121515_index_branch_operation_checklist_updated_by.sql` | `0cf042f9134f357837b4ffade4536f420d123ea9` | 227 |

This is a verified 12-file migration source manifest for PR #141, not a claim that every non-migration file in #141 or every historical PR is fully dispositioned.
