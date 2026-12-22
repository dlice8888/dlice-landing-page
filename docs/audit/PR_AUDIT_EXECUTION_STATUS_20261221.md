# PR #1–405 audit refresh — 2026-12-21

## Snapshot

- Repository: `dlice8888/dlice-landing-page`
- Staging HEAD at snapshot: `75473636f75f9db7912f1e1ecd36fc4f33aeabac`
- Actual PR records in #1–405: **384**
- Merged: **238**
- Open: **44**
- Closed-unmerged: **102**

The CSV manifest contains every actual PR record in the requested number range, with no missing or duplicate PR numbers. It refreshes live state, target/head branches, SHAs, dates, and disposition class. Status is not evidence of functional integration.

## Disposition totals

- `CLOSED_UNMERGED_OBSOLETE_CANDIDATE`: 2
- `CLOSED_UNMERGED_REVIEW_PROVIDER_ACCEPTANCE`: 2
- `CLOSED_UNMERGED_REVIEW_REQUIRED`: 57
- `CLOSED_UNMERGED_SUPERSEDED_CANDIDATE`: 41
- `MERGED_REPLACEMENT_OR_INTEGRATION_REVIEW_REQUIRED`: 238
- `OPEN_KEEP_UNTIL_SEMANTIC_REVIEW`: 44

- Merged PRs are retained as source/history and still require feature-level trace where their behavior is relevant.
- Open PRs remain open pending semantic review; do not close them based on age or status alone.
- Closed-unmerged PRs marked superseded/obsolete are not reopened unless a missing unique delta is proven.
- Closed-unmerged review/provider-acceptance PRs remain closed until the file-level diff and required runtime/provider evidence justify reopening.
- PR #404 is confirmed closed-unmerged and obsolete as an unsafe 970-file/1,911-commit `main` merge envelope duplicating the same feature head as PR #403. Keep #404 closed; continue the narrow Staging feature review in PR #403.
- PR #403 remains an open Draft: it contains a pure cutoff-price resolver and unit tests, but does not implement the atomic order/cutoff/payment workflow. Do not mark Reseller E2E done.
- PR #413 merged to Staging to require a protected SHA-256 Owner approval for the exact seven-product/39-tier manifest before any catalog/price import.
- PR #414 was closed as superseded by PR #415 after recreating the candidate from the current Staging base.
- PR #410 and PR #415 remain open pending exact-head CI/replay and Staging runtime acceptance.

## Product and price simulation policy

The seven-product/39-tier reseller manifest remains **pending Owner confirmation**. Its current deterministic SHA-256 is:

`9eb4296a0745a39135f0e98dc3b83d4785fadbfece9acd3bfacd8a22020b78cb`

PR #413 adds a protected GitHub Environment secret `RESELLER_PRICE_APPROVED_MANIFEST_SHA256`; the import script refuses all catalog/price writes unless the secret matches the exact manifest. No price import has been run. Staging currently has no approved mappings or active Standard/Reseller price policies for those seven products. Therefore no realistic POS/Reseller business transaction may use that unapproved manifest yet.

Synthetic values remain confined to technical boundary/contract tests. Staging E6 runners select Owner-approved active non-QA catalog products, effective price policies, approved recipes and Finished Goods scope, and fail closed when any are absent.

## Runtime and reconciliation evidence

- P01–P09 on Staging HEAD `be9c59c650c56a406b239b6b17a05f06905f0ec1`: 9 PASS. Cross-module O2C/Finance checks remained BLOCKED by HTTP 423 because the action-specific read paths were not yet certified. This is not current-head evidence for the later Staging HEAD.
- Cashier POS E6 on that same HEAD stopped before sale creation: Owner attestation RPC received SQLSTATE `42501` while reading `auth.users`. PR #410 replaces the direct Auth table read with Auth Admin confirmation and keeps the database RPC SECURITY INVOKER. It is not yet deployed or runtime-verified.
- Reseller E6 has not run: the seven products do not yet have approved active catalog mappings or price policies in Staging.
- Three online bank-transfer payment records are paid/verified at Rp220,000 each (Rp660,000 total). Each proof object exists in private Storage, but all three have identical object size (67,037 bytes) and ETag; each has zero settlement items and zero linked Finance journals. The shared fingerprint means the three files are not independent proof of three separate bank transfers. Do not create settlement/journal entries until source bank evidence is verified.
- Seven historical POS QA sales are Rp100 each, paid, and have no tender, receipt, or Finance journal. Four later QA sales have one tender, one receipt, and one journal each. Preserve the seven incomplete sales as historical audit evidence; do not delete them or fabricate accounting effects. Any cleanup must use a provenance-preserving fixture procedure.
- Tenant release flags remain `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`. Production remains audit-only.

## Migration history

The latest read-only source/history crosswalk at Staging found 174 applied versions and 174 source migration files, with no source-only or applied-only version prefixes. Sixteen rows have migration-name discrepancies, and two source migration files share identical content hashes. Version parity therefore does not establish clean provenance; preserve both applied files and resolve naming/duplicate lineage through an explicit provenance addendum. Do not rewrite or delete applied migrations.

## Remaining acceptance gates

1. Complete semantic file-level adjudication of the closed-unmerged PRs marked review-required; no bulk reopen/close.
2. Finish PR #410 exact-head migration replay and merge only after all required checks pass; then deploy the Edge Function and rerun Owner Cashier attestation.
3. Finish PR #415 exact-head CI. After merge to Staging, run P01–P09 and cross-module acceptance on that exact Staging HEAD. O2C and Finance reads must prove own-scope 200 / foreign-scope 403; Finance mutations remain blocked until their own acceptance.
4. Obtain explicit Owner approval of the seven-product/39-tier manifest and set the protected checksum secret. Then import via the existing Owner Auth flow and verify all 7 catalog mappings and 39 effective policies.
5. Run Cashier POS E6 and Reseller E6 using only approved products/prices/recipes/Finished Goods scope; reconcile sale/order, payment, settlement, receipt, Finance journal, production, Finished Goods, inventory ledger, and shift close.
6. Resolve the three online payment exceptions only with independent bank evidence; preserve the seven legacy POS QA sales unless a documented, authorized reversal/cleanup is proven.
7. Keep both release flags false until all authenticated tenant and E6 acceptance gates pass.
