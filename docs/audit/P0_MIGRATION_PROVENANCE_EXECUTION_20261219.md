# P0 migration provenance and source/deployment execution — 19 Dec 2026

## Scope and safety

- Repository: `dlice8888/dlice-landing-page`
- Staging receiver at audit start: `61a099637b53a5f529e8e7dc833ad9ac103ae822`
- Supabase Staging project: `higoadrzxnhzbbwhdbmh`
- Audit branch: `audit/p0-migration-provenance-replay-20261219`
- Audit PR: [#372](https://github.com/dlice8888/dlice-landing-page/pull/372), open and unmerged.
- Production: audit-only; no production mutation.
- Hosted Staging: read-only during this pass; no migration applied, no Edge Function deployed, no business fixture or transaction created.

## Migration source/history reconciliation

Live Supabase migration history and the exact Staging migration directory were read independently.

| Measure | Result |
|---|---:|
| Source SQL migration files | 167 |
| Applied migration records | 165 |
| Source-only / pending | 2 |
| Applied history without matching source version | 0 |
| Duplicate source version prefixes | 0 |
| Duplicate source SQL SHA-256 groups | 0 |

The two source-only files are:

| Version | Source path | Git blob SHA | SQL SHA-256 | Bytes |
|---|---|---|---|---:|
| 20261219192000 | `supabase/migrations/20261219192000_pos_owner_price_policy_snapshot.sql` | `fbff9d963c226f4b17104e794f073d0a157033ce` | `449ecfde143d6751f7a690492ab754a9547118c75d3ef5a819d9b2716bf31c57` | 13,864 |
| 20261219193000 | `supabase/migrations/20261219193000_reseller_catalog_owner_mapping.sql` | `68fe0ce9aee702eb97ddebf5186cb0a11b795495` | `526af46c37a1e05ee07006fe89cd71bfac853d03e5ae1108e8c3d0c96af8b7e3` | 5,251 |

Machine-readable inventory:

- `docs/audit/SUPABASE_APPLIED_MIGRATIONS_20261219.json`: exact read-only snapshot of the 165 applied version/name records.
- `docs/audit/SUPABASE_MIGRATION_PROVENANCE_20261219.json`: all 167 source files with Git blob SHA, byte size, raw SQL SHA-256, applied-history relation, duplicate fingerprint classification, object references, and dependency scan.
- Generator workflow: [run 50464556748](https://github.com/dlice8888/dlice-landing-page/actions/runs/50464556748), **SUCCESS**.

History-name relations:

- 149 EXACT_SOURCE_SUFFIX.
- 4 EXACT_FULL_FILENAME_STEM.
- 12 LEGACY_TIMESTAMP_ALIAS.
- 2 PENDING.

The 12 legacy timestamp aliases match the authoritative 14-digit applied version but retain a different 14-digit timestamp in the history `name` field. They are visible in the manifest and must not be silently normalized away.

The dependency scan is a schema-qualified lexical SQL scan, not a substitute for semantic review. The two pending migrations have the following resolved dependencies:

**20261219192000 — POS Owner price policy snapshot**

- Tables: `admin_audit_logs` (20261017183506), `products` and `pos_sale_items` (20261023175347), `pos_sale_receipts` and `pos_shifts` (20261124134101), `branches` (20261129104922), `pos_sale_tenders` and `pos_sales` (20261129145201), `customer_price_policies` (20261208141147).
- Functions: `pos_actor_can_access_branch` (20261129104908), `dlice_resolve_customer_product_price` (20261208141147).
- Changes: alters `pos_sale_items`; adds two constraints and an immutable snapshot trigger; replaces POS sale/receipt functions.
- ACL/search-path scan: 1 GRANT, 2 REVOKE, 3 search_path settings, 0 SECURITY DEFINER functions.

**20261219193000 — Reseller Owner catalog mapping**

- Tables: `admin_audit_logs` (20261017183506), `products` (20261023175347), `admin_profiles` (20261119155309), `tenant_product_catalog` (20261129104916), `tenants` (20261129144343).
- External platform objects: `auth.jwt`, `auth.users`.
- Changes: creates `dlice_map_reseller_order_catalog_atomic`.
- ACL/search-path scan: 1 GRANT, 1 REVOKE, 1 SECURITY DEFINER function, 1 search_path setting.

The second migration checks the active Owner profile and `raw_app_meta_data.platform_owner=true`; the RPC is service_role-only and uses an empty search_path. The source Edge Function also validates the authenticated Platform Owner before calling it.

Supabase migration history exposes version/name but does not store the applied SQL body checksum. Therefore the raw SHA-256 values prove the current source-file fingerprints, not historical byte-for-byte equality of every already-applied migration body.

## Disposable PostgreSQL replay

A test-only audit branch added:

- `supabase/tests/migration_provenance_source_pending_20261219.test.sql`
- Two pgTAP assertions for migration versions `20261219192000` and `20261219193000`.

Evidence:

- [Disposable replay run 50463348984](https://github.com/dlice8888/dlice-landing-page/actions/runs/50463348984)
- Job: `155707737890`
- Result: **SUCCESS**
- The disposable replay contained 168 SQL files: 167 repository migrations plus the isolated canonical-tenant fixture injected by the workflow.
- Both source-only migration versions were present in the disposable migration history.
- `pos_price_policy_snapshot.test.sql`: PASS.
- `reseller_catalog_owner_mapping.test.sql`: PASS.
- Full `supabase test db`: `Result: PASS`.
- Local HR onboarding and supplier-invoice isolation probes also passed.

This is disposable replay evidence only. It does not mean either migration has been applied to hosted Staging, and it is not reseller E2E or Finance E6.

## Live Staging dependency/ACL preflight

Read-only SQL confirmed:

- `pos_sale_items`, `customer_price_policies`, and `tenant_product_catalog` already exist.
- `dlice_resolve_customer_product_price` exists, is SECURITY DEFINER with an empty search_path, and is executable by service_role only.
- Existing `erp_create_pos_sale` and `erp_get_pos_receipt` functions are service_role-only.
- The Owner catalog mapping RPC is not present in live Staging.
- The POS price snapshot columns, constraint, and immutable trigger are not present in live Staging.
- The canonical `dlice-default` Standard seller tenant exists exactly once.

## Edge Function source/deployment drift

Live Staging `dlice-orders` is ACTIVE at version 118 with `verify_jwt=false`.

A byte-for-byte comparison was performed between the deployed `index.ts` and the Staging branch source:

- Staging source: 470,553 characters / 5,599 lines.
- Deployed version 118: 455,759 characters / 5,390 lines.
- Exact string match: **false**.
- Line-set comparison: 165 source-only lines and 6 deployed-only lines.
- `tenant-permissions.ts` and `password-security.ts` match exactly.

Material differences:

- Staging source contains `erp-map-reseller-order-catalog` and calls `dlice_map_reseller_order_catalog_atomic`; deployed version 118 has no such action or RPC call.
- Staging source contains `list_unified_order_queue` and `list_order_timeline` actions; deployed version 118 lacks both.
- Public checkout source uses the supplied idempotency key as the tracking token, adds canonical request/idempotency handling, and validates a five-digit delivery postal code.
- Deployed version 118 generates a random tracking token and lacks those source changes.
- The six deployed-only lines remain in the older checkout path; this is not a clean additive deployment.

Disposition: **DEPLOY BLOCKED** until the hosted migrations are separately authorized/applied and the complete Edge diff plus anonymous buyer, authenticated reseller, authorization, and idempotency contracts are accepted. No Edge Function deployment was attempted.

## Owner Pricing & Catalog preflight

Read-only live Staging query found:

- Product `A` (`item-a`) already exists with legacy `unit_price_idr=10000`, but `is_active=false`.
- Product A has no active Standard price policy, no active reseller price policy, and no published canonical catalog mapping.
- Active Standard price policies: 0.
- Active reseller price policies: 0.
- Published canonical catalog items: 0.

Do not activate Product A or create/publish pricing records until the Owner workflow records the required approval and effective policy. Preserve the established seed rule: Product A at Rp10,000; remaining buyer and reseller prices are entered through Owner controls.

## PR36 exact-head file manifest and collision scan

The 13 Dec path-only manifests were superseded by:

- Output: `docs/audit/PR36_FILE_MANIFEST_20261219.json`
- Generator: `scripts/audit/rebuild-pr36-file-manifest.py`
- Combined successful rebuild: [run 50464556748](https://github.com/dlice8888/dlice-landing-page/actions/runs/50464556748)
- Receiver Staging SHA: `61a099637b53a5f529e8e7dc833ad9ac103ae822`

Manifest totals:

| Measure | Result |
|---|---:|
| PR cohort | 36 |
| PR-path occurrences | 3,861 |
| Unique paths | 1,154 |
| Repeated path occurrences across PRs | 2,707 |
| Modified | 379 |
| Added | 2,956 |
| Deleted | 526 |
| Missing patch fingerprints | 0 |
| Duplicate path entries within a PR | 0 |

Every path records the PR's current base/head refs and SHAs, status, old/new blob SHA, byte size, SHA-256 of the actual per-file binary patch, and the Staging receiver object identity/relation. Four gitlink entries are represented by gitlink commit SHA and null blob/size fields because a gitlink is not a blob. Rename detection is disabled; a rename is represented as delete+add.

Receiver relation counts across occurrences:

- 2,649 SAME_AS_PR_HEAD.
- 959 DIFFERS_FROM_PR_HEAD.
- 253 ABSENT_FROM_STAGING.

Blob-equality collision scan across the 1,154 unique paths:

- 301 candidate collision paths with multiple candidate blob variants.
- 277 of those have at least one variant equal to the Staging receiver.
- 24 are absent from Staging.
- 662 paths have candidate content already present/absent as expected.
- 190 single-candidate paths differ from Staging.
- 1 candidate deletion targets a path still present in Staging.

These are blob-level classifications only. They are not semantic KEEP/ABSORB/SUPERSEDED/REPLACE/DROP decisions.

Highest-collision paths:

- `supabase/functions/dlice-orders/index.ts`: 23 PR occurrences, 22 candidate blob variants.
- `.github/workflows/quality-checks.yml`: 20 occurrences, 20 variants.
- `.github/workflows/disposable-migration-replay.yml`: 15 occurrences, 11 variants.

PR #246 has 939 raw path occurrences and all 939 match the Staging receiver; its head is the Staging HEAD and its base is `main`, so it is a promotion envelope, not a domain PR to merge into Staging. PR #217 has 670 occurrences (546 same, 88 different, 36 absent); PR #290 has 776 (717 same, 59 different); PR #117 has 207 (131 same, 61 different, 15 absent).

The separate metadata snapshot `docs/audit/PR36_CURRENT_STATUS_SNAPSHOT_20261219.json` records 32 open, 3 closed unmerged (#223, #289, #290), and 1 merged (#286). The 301 collision paths require semantic comparison and canonical ownership adjudication before port/merge decisions.

## Release governance

Read-only GitHub API checks returned:

- `main`: `protected=false`; required status-check enforcement is off.
- `staging`: `protected=false`; required status-check enforcement is off.
- Repository rulesets: none returned.

This remains a release-governance blocker. Do not treat a successful disposable replay as authorization to merge or deploy.

## Current P0 disposition

| Work item | Status |
|---|---|
| Reconcile 167 source / 165 applied | PASS — 165 version matches, 2 pending, 0 source/history orphans, 0 duplicate version prefixes |
| SQL source fingerprints for 167 files | PASS — SHA-256 generated; 0 duplicate fingerprint groups |
| Historical applied-body equality | PARTIAL — Supabase history has no stored body checksum; 12 history-name aliases remain visible |
| Review two pending migrations | PASS — dependencies, constraints, grants, search_path, and disposable replay reviewed |
| Disposable PostgreSQL replay | PASS — run 50463348984 |
| PR36 exact-head file manifest | PASS — run 50464556748; 36 PRs / 3,861 path occurrences |
| PR36 semantic ownership adjudication | OPEN — 301 candidate collision paths still need semantic disposition |
| POS price snapshot source/deployment review | PARTIAL — source replay passed; hosted schema and deployed function remain old |
| Owner reseller mapping source/deployment review | BLOCKED — RPC is absent from live Staging and Edge version 118 |
| Hosted Staging migration application | HOLD — requires explicit `confirm_staging_mutations=true` authorization |
| Deploy `dlice-orders` | HOLD — source/deployment drift and buyer/reseller acceptance unresolved |

No hosted Staging migration, Edge Function deployment, Owner price approval, reseller transaction, payment, or Finance posting was performed in this pass.
