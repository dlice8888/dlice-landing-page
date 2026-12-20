# PR inventory manifest #1–#405 — 2026-12-21

Repository: `dlice8888/dlice-landing-page`  
Staging HEAD audited: `f676c085ee0b3c95c0e3f7e0dab5990c629fc356`  
Source: GitHub REST pull-request collection, `state=all`, pages of 100, filtered to PR numbers ≤405.

## Inventory totals

- Actual PR records returned: **384**
- Merged: **238**
- Open: **45**
- Closed-unmerged: **101**
- Missing numeric slots in #1–#405: **21** (absence from PR collection is not evidence that a PR existed).

The CSV is a metadata manifest (title, base/head refs and SHAs, file/change counts, dates, and triage class). It is not proof that every function is connected end-to-end. A complete functional decision still requires changed-file provenance, semantic diff review, dependency mapping, migration/RLS/API/UI/test/runtime trace, and exact-head evidence.

## Disposition rules

- `MERGED_REPLACEMENT_OR_INTEGRATION_REVIEW_REQUIRED`: merged state is recorded, but does not alone certify full workflow E2E.
- `OPEN_KEEP_UNTIL_SEMANTIC_REVIEW`: retain open until dependency and exact-head test review.
- `CLOSED_UNMERGED_SUPERSEDED_CANDIDATE`: prior audit has a proposed replacement; verify replacement commit and tests before treating as final.
- `CLOSED_UNMERGED_REVIEW_REQUIRED`: do not reopen or close without semantic review.

No mass reopen/close is performed. The already verified superseded candidates remain subject to the replacement evidence and detailed disposition in the existing audit addendum.

## Known live release facts

- P01–P09 pass on exact Staging HEAD `f676c085...` (run 50666491964).
- Cross-module O2C/Finance responses HTTP 423 mean release-gate BLOCKED, not role-authorization PASS.
- Cashier POS E6 and Reseller E6 have no authenticated E6 run on this HEAD.
- Production remains audit-only.
