# Staging Reconciliation — 2026-12-19

**Environment:** Supabase Staging `higoadrzxnhzbbwhdbmh`  
**Observed at:** 2026-12-19 18:19:25 UTC  
**Scope:** Read-only database reconciliation. No business rows, memberships, or balances were mutated.

## Executive result

Staging contains real POS and finance rows, but the end-to-end acceptance state is **PARTIAL / BLOCKED**. Payment settlement matching is internally consistent. Seven paid cash sales have no journal entry or receipt, 35 shifts remain open for more than seven days, standard-order payment rows contain duplicates, and no reseller-order, inventory-ledger, or production-batch rows exist.

## 1. Table counts

| Entity | Rows | Assessment |
|---|---:|---|
| Standard orders | 7 | Present; operational completion not proven |
| Order items | 21 | 3 per order |
| Payment records | 6 | 3 paid, 3 pending verification |
| Finance journal entries | 166 | All posted |
| POS sales | 130 | 107 paid, 23 pending |
| POS sale receipts | 100 | 7 paid cash sales missing receipts |
| Payment settlements | 66 | All status `matched` |
| Payment settlement items | 66 | All linked to a POS sale |
| Reseller sales orders | 0 | No reseller E2E transaction evidence |
| Inventory stock ledger | 0 | No stock-ledger E2E evidence |
| Production batches | 0 | No production E2E evidence |
| POS shifts | 47 | 35 open, 12 closed |
| POS shift-close snapshots | 4 | Only 4 of 12 closed shifts have a snapshot |
| Cash reconciliations | 0 | No cash reconciliation records |
| POS cash reconciliation snapshots | 0 | No cash reconciliation snapshots |

## 2. Standard order and payment reconciliation

All 7 orders have 3 order items; each order's item total matches its product subtotal of Rp220.000. All have operational status `received`, fulfillment status `unassigned`, and no business order number.

Payment records:
- Orders 1 and 2 each have two records for Rp220.000: one `paid` and one `pending_verification`. The pending record duplicates the paid amount and requires source-level disposition; it must not be counted as an additional collection.
- Order 3 has one paid Rp220.000 record.
- Order 5 has one pending-verification Rp220.000 record.
- Orders 4, 6, and 7 have no payment record and remain unpaid.

The six payment records comprise 3 paid and 3 pending-verification rows, Rp660.000 in each status bucket. None of these standard-order payment records is represented by a finance journal source in the current 166-entry journal set. These rows therefore do not establish Finance E6.

## 3. POS sales and finance journal reconciliation

POS sales by payment method/status:

| Status | Method | Sales | Sales total | Journal + receipt coverage |
|---|---|---:|---:|---|
| Paid | Bank transfer | 34 | Rp2.040.000 | 34/34 |
| Paid | Cash | 37 | Rp1.561.100 | 30/37 |
| Paid | Midtrans | 3 | Rp180.000 | 3/3 |
| Paid | QRIS | 33 | Rp1.980.000 | 33/33 |
| Pending | Bank transfer | 1 | Rp60.000 | No journal/receipt expected while pending |
| Pending | Midtrans | 22 | Rp1.320.000 | No journal/receipt expected while pending |

There are 100 `pos_sale_payment` journal entries for 100 distinct POS sale IDs, totalling Rp5.760.400. Each of those 100 sales has a POS receipt. The seven uncovered paid cash sales are each Rp100, total **Rp700**; none has a journal entry, receipt, or associated shift-close snapshot. Their shifts are closed. This is an evidenced reconciliation gap, not an inferred cash variance.

## 4. Settlement batch reconciliation

All 66 payment settlements have status `matched`. Each has a settlement item; all 66 item amounts match the linked POS sale totals, and all 66 settlement journal entries link to the settlement header and match its gross amount.

- 33 bank-transfer settlement items: Rp1.980.000.
- 33 QRIS settlement items: Rp1.980.000.
- Total settlement gross, net, item amount, and linked journal amount: **Rp3.960.000**.

These are settlement/clearing records. Do not add the Rp3.960.000 a second time to POS revenue when interpreting the journal total.

## 5. Shift and cash controls

There are 35 open shifts, all older than seven days, with combined expected cash of Rp4.960.000 and no counted-cash values. Twelve shifts are closed; only four have shift-close snapshots. There are zero rows in both `cash_reconciliations` and `pos_cash_reconciliation_snapshots`.

Do not auto-close these shifts or manufacture counted cash. They require an authorized operator to verify physical cash and source records before a close/reconciliation action.

## 6. Release and acceptance disposition

| Acceptance area | Status | Evidence / blocker |
|---|---|---|
| Standard order | PARTIAL | 7 orders and items exist; duplicate payment rows, missing Finance journal linkage, fulfillment unassigned |
| POS settlement | PARTIAL | 66/66 settlement batches and items reconcile |
| POS cash / shift close | GAP | 7 paid cash sales (Rp700) without journal/receipt; 35 stale open shifts; zero cash reconciliation rows |
| Finance E6 | BLOCKED | Source linkage for standard orders absent; cash gaps remain |
| Reseller E2E | NOT VERIFIED | 0 reseller sales orders |
| Inventory E2E | NOT VERIFIED | 0 stock ledger rows |
| Production E2E | NOT VERIFIED | 0 production batches |
| Tenant P01–P09 | BLOCKED | Latest executed candidate probe run failed Cashier preflight; P01 failed and P02–P09 did not execute |

### Tenant probe evidence

Run [#50522019867](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522019867) executed against candidate commit `540d9664cee15de20617e8de25f55e29c725c854`. The missing/invalid-auth contract probe passed for 287 actions and 574/574 requests. The tenant preflight resolved the Cashier secret to masked suffix `e1cd`, which had zero active Cashier memberships and zero valid Cashier branch assignments; P01 failed and P02–P09 were blocked. The verified Cashier account expected by the staging fixture ends in `e01b`. The Environment secret must be corrected and the acceptance workflow rerun against the latest PR head before tenant isolation can be accepted.

## 7. Safety and evidence boundaries

- This report is read-only evidence; no financial amounts, shift states, payment statuses, or membership rows were changed.
- Do not mark the seven missing cash sales reconciled without source evidence.
- Do not count pending payment records as collections.
- Do not treat matched settlement clearing as additional sales revenue.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` must remain unchanged until authenticated P01–P09 and E6 acceptance pass.


---

## 8. Verification addendum — 2026-12-19 18:28 UTC

This addendum supersedes the earlier Tenant P01–P09 disposition above. The historical failed run is retained as an audit trail; the corrected identity was revalidated on the exact PR head.

### Exact-head tenant acceptance

- Candidate commit: `3f5a81265dda0c8edd5f41d5eacccde41f854026`.
- Workflow: [Staging Tenant Isolation Acceptance #50523579355](https://github.com/dlice8888/dlice-landing-page/actions/runs/50523579355).
- Job: [Run read-only role-based P01–P09](https://github.com/dlice8888/dlice-landing-page/actions/runs/50523579355/job/155894094932).
- Result: **PASS 9/9; FAIL 0; BLOCKED 0; SKIPPED 0**.
- Six Auth identity preflights passed. Cashier identity suffix `e01b` resolved to exactly one active Cashier membership and one valid active branch assignment.
- P01 Owner allowlist: HTTP 200.
- P02 Branch Manager profile: PASS.
- P03 IT has no operational profile: PASS.
- P04 assigned-branch inventory read: HTTP 200, 2 scoped rows.
- P05 unassigned same-tenant and foreign-tenant inventory: HTTP 403 / 403.
- P06 IT has no membership/profile/assignment: HTTP 401.
- P07 IT inventory access: HTTP 401.
- P08 direct REST/RLS and Storage access denied as expected.
- P09 direct stock-transfer RPC: HTTP 403.
- The separate missing/invalid-credential probe covered 287 admin/ERP actions and 574 requests; all 574 passed.
- Sanitized evidence artifact: [artifact 17324251156](https://github.com/dlice8888/dlice-landing-page/actions/runs/50523579355/artifacts/17324251156).

### Exact-head CI and replay

All following runs checked out the exact candidate SHA above and completed successfully:

| Workflow | Run | Result |
|---|---:|---|
| Disposable local Supabase migration replay | [50522767113](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767113) | PASS |
| Free CRM disposable database replay and security contracts | [50522767167](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767167) | PASS |
| Free quality checks | [50522767152](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767152) | PASS |
| Staging Workflow Mutation Policy Audit | [50522767086](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767086) | PASS |
| Procurement requisition / receiving contracts | [50522767209](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767209), [50522767140](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767140) | PASS |
| Stock transfer same-tenant boundary | [50522767121](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767121) | PASS |
| Feature acceptance / Midtrans contracts | [50522767090](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767090) | PASS |
| Kitchen KDS offline contracts | [50522767102](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767102) | PASS |
| Staging runtime CORS probes | [50522767105](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767105) | PASS |
| QA Finance Controller provisioning contract tests | [50522767109](https://github.com/dlice8888/dlice-landing-page/actions/runs/50522767109) | Contract tests PASS; actual `provision-qa-finance-controller` job SKIPPED |

The skipped provisioning job is not an identity-provisioning PASS and must not be represented as one.

### Fresh read-only Staging count check

A second read-only query at verification time returned the same core counts as the 18:19 UTC snapshot: 7 orders, 21 order items, 6 payment records, 166 finance journal entries, 130 POS sales, 100 receipts, 66 settlements and 66 settlement items, 0 reseller orders, 0 inventory stock-ledger rows, 0 production batches, 47 shifts, 4 shift-close snapshots, and 0 cash reconciliations / cash-reconciliation snapshots. The prior amount-level reconciliation remains applicable; no rows were written.

### Supabase security lint disposition

The current security advisor reports `public.pos_resolve_tenant_account_type(uuid)` as an authenticated-executable SECURITY DEFINER function. Read-only inspection confirms:
- `anon` cannot execute it; `authenticated` can; `service_role` is not granted execution.
- It requires `auth.uid()`, checks the caller's platform-owner claim or active membership in the requested tenant, and only returns account type for active/trial tenants.
- It has an empty `search_path` and schema-qualifies referenced relations.

This is an intentional authenticated resolver with in-function authorization, not an anonymous endpoint. Retain the warning as a reviewed exception unless the implementation is redesigned with equivalent least-privilege semantics. A separate Auth warning remains: leaked-password protection is disabled and requires an Auth configuration change.

### Updated acceptance

- Tenant P01–P09: **PASS** on exact PR head.
- Disposable migration replay / CRM replay / contract suite: **PASS** on exact PR head.
- Standard order E2E: **PARTIAL**.
- POS cash and shift-close reconciliation: **GAP**.
- Finance E6: **BLOCKED**.
- Reseller E2E, Inventory E2E, Production E2E: **NOT VERIFIED**.
- Authenticated browser acceptance for each live role: **NOT VERIFIED**.
- Release gates remain `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`. P01–P09 is a required security gate, not a substitute for business E6 or authenticated browser acceptance.
- Production remains untouched. No direct Auth user mutation, fabricated business rows, financial adjustment, shift closure, or release-flag change was performed.


## 9. Migration source-to-Staging cross-check — 2026-12-19 18:34 UTC

A fresh repository directory listing and Supabase migration-history query were compared:

- Repository source files: **167** SQL migrations.
- Supabase Staging applied history: **165** migrations.
- The two source migrations absent from Staging history are:
  1. `20261219192000_pos_owner_price_policy_snapshot.sql`
  2. `20261219193000_reseller_catalog_owner_mapping.sql`
- Disposable local Supabase replay of the repository migration set passed on candidate commit `3f5a812...`; this proves the source set replays in a clean disposable database, not that these two migrations have been applied to live Staging.

### Migration 20261219192000 — Owner POS price policy snapshot

Reviewed source behavior:
- Adds immutable per-line policy ID/version, customer type, scope, effective time, resolution time, and JSON price snapshot to `pos_sale_items`.
- Replaces `erp_create_pos_sale` so POS price resolution must come from `dlice_resolve_customer_product_price`; no fallback to `products.unit_price_idr`.
- Requires a valid open shift, branch actor scope, approved/published catalog mapping, and an effective Owner price policy.
- Restricts the sale/receipt functions to service-role execution and makes price snapshots immutable after insertion.

Current Staging prerequisites are not satisfied:
- `customer_price_policies`: **0 rows**.
- Product `A` (`item-a`): inactive; legacy `unit_price_idr=10000` is not an approved policy.
- Existing `dlice-default` tenant catalog row is a non-active `[TEST ONLY]` QA fixture with `pending_approval` status.
- No eligible active product mapping is currently published for the standard seller tenant.

**Disposition: HOLD / DO NOT APPLY to Staging yet.** Applying this migration before Owner activates/publishes the intended product and creates an effective approved price policy would make POS sale creation fail closed with `CUSTOMER_PRICE_PRODUCT_NOT_PUBLISHED` or `CUSTOMER_PRICE_POLICY_NOT_FOUND`. This is the correct fail-closed behavior, but it would interrupt live Staging POS acceptance.

### Migration 20261219193000 — reseller catalog Owner mapping

Reviewed source behavior:
- Adds/replaces a service-role-only atomic catalog mapping function.
- Requires an active Platform Owner admin profile and `raw_app_meta_data.platform_owner=true`.
- Restricts seller catalog target to active/trial standard tenant `dlice-default`.
- Rejects inactive, QA-fixture, and test-only products; requires an evidence reference; records explicit Owner approval and audit log.
- Does not create public branch capacity.

Current Staging:
- `dlice-default`: 1 catalog row, but it is the inactive QA-only fixture above; 0 active approved mappings.
- `staging-reseller`: 0 catalog rows and 0 active approved mappings.
- No eligible approved catalog mapping exists to support reseller E2E.

**Disposition: HOLD pending Owner catalog selection and evidence.** Do not call the mapping function with fabricated evidence or QA-only products. The mapping function itself is service-role-only; its execution requires the official Owner workflow and source evidence.

### Required safe order

1. Owner activates/approves the intended real product catalog entry; product `A` remains the only explicitly stated seed-price candidate at Rp10.000, but its inactive state must be resolved through Owner controls.
2. Owner creates and approves the effective standard price policy for `A`; other prices remain Owner-entered and are not inferred from legacy product columns.
3. Owner approves eligible reseller catalog mappings with real evidence references.
4. Recheck policy, catalog, tenant scope, and effective-date rows read-only.
5. Apply migration 19192000 and 193000 sequentially to Staging only after exact-head dependency review and explicit Staging mutation authorization.
6. Re-run POS price snapshot, Owner approval, reseller catalog, reseller H-2, and tenant-boundary contracts; then perform authenticated positive-path E2E and ledger reconciliation.

No migration was applied and no catalog, product, or price-policy row was changed during this review.


## 10. Deployed Edge Function boundary review — 2026-12-19 18:37 UTC

Read-only inspection of the currently deployed Staging `dlice-orders` Edge Function (version 118; `verify_jwt=false`) confirms that the function performs application-level authentication:
- Admin/ERP paths resolve the Bearer token with Supabase Auth `getUser(token)`, require an active `admin_profiles` row, and resolve tenant membership permissions; Platform Owner additionally requires the server allowlist and `app_metadata.platform_owner=true`.
- Public checkout/catalog routing actions remain explicitly blocked with HTTP 423 while `PUBLIC_TENANT_ROUTING_RELEASED=false`.
- Tenant-sensitive admin/ERP actions remain fail-closed unless individually certified; the function-level tenant release constant is false.
- Public token-based tracking/payment flows and username/password login are served by this shared function, explaining why the gateway-level JWT verification flag is not sufficient by itself to turn on globally. Do not simply change `verify_jwt` to true without splitting the public/login and authenticated routes and revalidating them.

**Disposition:** retain `verify_jwt=false` only with the current application-level auth contract and existing CORS/rate-limit protections; this is not a release approval. Keep both release gates false. A future hardening change should split public/login and authenticated routes into separate Edge Functions, enable gateway JWT verification on the authenticated function, and run the full positive/negative auth matrix before deployment.

### Current Supabase warnings
- Leaked-password protection remains disabled (Auth configuration warning).
- `public.pos_resolve_tenant_account_type(uuid)` is SECURITY DEFINER and executable by authenticated users. Read-only inspection confirmed an in-function `auth.uid()` check, active membership / platform-owner claim check, tenant-status check, and empty `search_path`; anon execution is denied. Keep it as a reviewed warning until a least-privilege redesign is implemented and tested.

No Edge Function was deployed or changed in this review.


## 11. Latest Staging row-count and membership refresh — 2026-12-19 18:39 UTC

A further read-only SQL refresh confirms the following current counts:

| Entity | Rows |
|---|---:|
| Standard orders / items / payment records | 7 / 21 / 6 |
| Finance journal entries | 166 |
| POS sales / receipts | 130 / 100 |
| Payment settlements / settlement items | 66 / 66 |
| Reseller sales orders | 0 |
| Inventory stock ledger | 0 |
| Production batches | 0 |
| POS shifts / close snapshots | 47 / 4 |
| Cash reconciliations / POS cash reconciliation snapshots | 0 / 0 |
| Customer price policies | 0 |
| Tenant product catalog mappings | 1 |

Tenant membership/catalog refresh:
- `dlice-default` (Standard, active): 3 active memberships, 1 catalog row, **0 approved active product mappings**.
- `staging-reseller` (Reseller, trial): 1 active membership, 0 catalog rows, **0 approved active product mappings**.
- `staging-isolation` (Standard, trial): 0 active memberships, 0 catalog rows.

This confirms that the reseller tenant Owner membership exists but there is still no operational reseller membership/catalog mapping or reseller order. The one active membership is not evidence that reseller sales workflow is ready. No data changed.


## 12. Buyer catalog publication branch preflight — 2026-12-19 18:41 UTC

The deployed `erp-publish-tenant-product-catalog` action requires every supplied branch to be active, non-QA, belong to the target tenant, and have `accepts_online_orders=true`. A read-only branch preflight found:
- `dlice-default`: 4 active non-QA branches, **0** active branches accepting online orders; 150 additional branches are planned and inactive.
- `staging-reseller`: 1 active non-QA branch, `accepts_online_orders=false`.
- `staging-isolation`: 1 active non-QA branch, `accepts_online_orders=false`.

This is an additional precondition beyond activating product A and creating its Owner-approved price policy. The buyer catalog cannot be published to any current branch under the existing guard. Do not change `accepts_online_orders` merely to pass QA; Owner/Operations must confirm the real branch's online-order readiness, service area, fulfillment capacity, and operational support first. The 150 planned branches must not be activated as fixtures.
