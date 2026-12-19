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
