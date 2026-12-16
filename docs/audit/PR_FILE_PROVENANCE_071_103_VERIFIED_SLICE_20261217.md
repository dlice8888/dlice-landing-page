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
