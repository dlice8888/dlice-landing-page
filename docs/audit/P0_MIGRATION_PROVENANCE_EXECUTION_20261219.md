# P0 migration provenance and source/deployment execution — 19 Dec 2026

## Scope and safety

- Repository: `dlice8888/dlice-landing-page`
- Staging reference at audit start: `61a099637b53a5f529e8e7dc833ad9ac103ae822`
- Supabase Staging project: `higoadrzxnhzbbwhdbmh`
- Production: audit-only; no production mutation.
- Supabase Staging: read-only during this pass; no migration applied, no Edge Function deployed, no business fixtures or transactions created.

## Migration inventory

Live Supabase migration history and the exact Staging migration directory were read independently.

| Measure | Result |
|---|---:|
| Source SQL migration files | 167 |
| Applied migration records | 165 |
| Source-only / pending | 2 |
| Applied history without source filename | 0 |
| Duplicate 14-digit source version prefixes | 0 |

The two source-only files are:

| Version | Source path | Git blob SHA | Bytes | Disposition |
|---|---|---|---:|---|
| 20261219192000 | `supabase/migrations/20261219192000_pos_owner_price_policy_snapshot.sql` | `fbff9d963c226f4b17104e794f073d0a157033ce` | 13,864 | Replay passed; not applied to Staging |
| 20261219193000 | `supabase/migrations/20261219193000_reseller_catalog_owner_mapping.sql` | `68fe0ce9aee702eb97ddebf5186cb0a11b795495` | 5,251 | Replay passed; not applied to Staging |

The 14-digit applied version is the authoritative history key. Supabase migration history does not retain the original SQL body checksum for every applied migration; Git blob SHA identifies the current source blob but must not be represented as proof that the historical applied body was byte-identical.

## Disposable replay evidence

A test-only audit branch was created:

- Branch: `audit/p0-migration-provenance-replay-20261219`
- Commit: `b0de767e898abd374a2ec6e8aededa8ed69e41ec`
- Added test: `supabase/tests/migration_provenance_source_pending_20261219.test.sql`
- Workflow: [Disposable local Supabase migration replay](https://github.com/dlice8888/dlice-landing-page/actions/runs/50463348984)
- Run ID: `50463348984`
- Job ID: `155707737890`
- Result: **SUCCESS**

Evidence from the completed job:

- Disposable replay contained 168 SQL files: 167 repository migration files plus the isolated canonical-tenant fixture injected by the workflow.
- All repository migrations applied to the disposable local database.
- The new pgTAP assertion file passed and confirmed both `20261219192000` and `20261219193000` were present in disposable migration history.
- `pos_price_policy_snapshot.test.sql` passed.
- `reseller_catalog_owner_mapping.test.sql` passed.
- The full `supabase test db` suite returned `Result: PASS`.
- Local HR onboarding and supplier-invoice runtime probes passed, including idempotency and cross-tenant denial checks.

This is disposable replay evidence only. It does not mean either migration has been applied to hosted Staging, nor does it constitute reseller E2E or Finance E6.

## Dependency and ACL preflight against live Staging

Before replay, read-only SQL confirmed:

- `pos_sale_items`, `customer_price_policies`, and `tenant_product_catalog` exist.
- `dlice_resolve_customer_product_price` exists, is SECURITY DEFINER with an empty search_path, and is executable by service_role only.
- Existing `erp_create_pos_sale` and `erp_get_pos_receipt` functions are service_role-only.
- The Owner catalog mapping RPC is not yet present in live Staging.
- The POS price snapshot columns, constraint, and immutable trigger are not yet present in live Staging.
- The new mapping migration explicitly revokes PUBLIC/anon/authenticated execution and grants service_role only; the pgTAP test verifies this on the disposable database.

The mapping RPC is called from the source Edge Function only after `getAdmin` validates the user and the Platform Owner identity check passes. The database function independently checks the active Owner profile and `raw_app_meta_data.platform_owner=true`.

## Edge Function source/deployment drift

Live Staging `dlice-orders` is ACTIVE at version 118 with `verify_jwt=false`.

A byte-for-byte source comparison was performed between the deployed `index.ts` returned by Supabase and the Staging branch file:

- Staging source `index.ts`: 470,553 characters / 5,599 lines.
- Deployed version 118 `index.ts`: 455,759 characters / 5,390 lines.
- Exact string match: **false**.
- 165 source-only lines and 6 deployed-only lines were identified by line-set comparison.
- The deployed `tenant-permissions.ts` and `password-security.ts` files exactly match their Staging source files.
- The source contains `erp-map-reseller-order-catalog` and calls `dlice_map_reseller_order_catalog_atomic`; deployed version 118 does not contain that RPC call/action.

Disposition: **DEPLOY BLOCKED** until migration application is separately approved and the complete source/deployment diff plus relevant Edge Function authorization contracts are reviewed. No Edge Function deployment was attempted.

## Owner Pricing & Catalog preflight

Read-only live Staging query found:

- Canonical `dlice-default` Standard seller tenant exists exactly once.
- Product `A` (`item-a`) already exists with legacy `unit_price_idr=10000`, but `is_active=false`.
- Product A has no active Owner price policy, no active reseller price policy, and no published canonical catalog mapping.
- There are currently zero active Standard price policies, zero active reseller price policies, and zero published canonical catalog items.

Do not activate Product A or create/publish pricing records until the Owner workflow records the required approval and effective policy. Preserve the established seed rule: Product A at Rp10,000; remaining buyer and reseller prices are entered through Owner controls.

## PR36 current status and manifest limitation

The historical PR36 cohort contains 36 PRs. Current GitHub status snapshot:

- 32 open.
- 3 closed without merge: #223, #289, #290.
- 1 merged: #286.
- PR #246 remains open and its head SHA is the current Staging HEAD `61a099637b53a5f529e8e7dc833ad9ac103ae822`; it is a Staging promotion envelope, not a domain implementation owner.

The 13 Dec path-only manifests were superseded by a generated exact base/head manifest:

- Output: `docs/audit/PR36_FILE_MANIFEST_20261219.json`
- Generator: `scripts/audit/rebuild-pr36-file-manifest.py`
- Workflow: [PR36 exact file manifest rebuild](https://github.com/dlice8888/dlice-landing-page/actions/runs/50463980204)
- Run ID: `50463980204`; job result: **SUCCESS**
- Receiver Staging SHA: `61a099637b53a5f529e8e7dc833ad9ac103ae822`
- 36 PRs; 3,861 PR-path occurrences (not unique repository paths).
- Per path: PR base/head SHAs, status, old/new blob SHA, old/new byte size, SHA-256 of the actual per-file binary patch, and the receiver blob SHA/relation.
- Status counts: 379 modified, 2,956 added, 526 deleted.
- Receiver relation counts: 2,649 SAME_AS_PR_HEAD, 959 DIFFERS_FROM_PR_HEAD, 253 ABSENT_FROM_STAGING.
- No duplicate path entries within any PR; zero missing patch fingerprints.
- Four gitlink entries are represented by gitlink commit SHA and null blob/byte-size fields, because a gitlink is not a blob.
- Raw diff disables rename detection, so a rename is represented as delete+add; occurrence counts can exceed GitHub's UI `changed_files` count.

The separate metadata snapshot is `docs/audit/PR36_CURRENT_STATUS_SNAPSHOT_20261219.json`: 32 open, 3 closed unmerged (#223, #289, #290), and 1 merged (#286). The manifest is now rebuilt; port/merge decisions still require semantic comparison and ownership adjudication.

## Release governance

Read-only GitHub API checks returned:

- `main`: `protected=false`; required status-check enforcement is off.
- `staging`: `protected=false`; required status-check enforcement is off.
- Repository rulesets: none returned.

This remains a release-governance blocker. Do not treat a successful disposable replay as authorization to merge or deploy.

## Current P0 disposition

| Work item | Status |
|---|---|
| Reconcile 167 source / 165 applied | PASS — 2 pending, 0 source/history orphans, 0 duplicate version prefixes |
| Review two pending migration files | PASS — dependency/ACL review and disposable replay passed |
| Disposable PostgreSQL replay | PASS — run 50463348984 |
| SQL fingerprint / applied-body proof | PARTIAL — Git blob IDs known; history does not retain body checksums |
| PR36 exact-head file manifest | OPEN — old path-only manifest is stale |
| POS price snapshot source/deployment review | PARTIAL — migration replay passed; live deployment remains old |
| Owner reseller mapping source/deployment review | BLOCKED on Edge Function drift |
| Deploy `dlice-orders` | HOLD — no Staging migration applied; source/deployment diff unresolved |

No hosted Staging migration, Edge Function deployment, Owner price approval, reseller transaction, payment, or Finance posting was performed in this pass.
