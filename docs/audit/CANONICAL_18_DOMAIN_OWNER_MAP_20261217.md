# Canonical 18-domain owner map — 2026-12-17

This is a current disposition map, not a claim that all 18 domains are complete. A canonical owner is assigned only where a merged PR and its scope are supported by current evidence. "No single owner yet" means the domain still has multiple historical/stacked PRs or lacks a fully proven unique-change ledger.

| # | Canonical domain | Current owner / source | State | Residual / superseded disposition |
|---:|---|---|---|---|
| 1 | Executive Command Center | #103 | MERGED | #76 is superseded; its Command Center migration and SQL test are byte-identical to #103. Broader executive dashboard E6 not proven. |
| 2 | POS & Checkout | #203/#205/#207 feature stack; no single owner PR assigned | PARTIAL | #210/#214/#232 contain acceptance/backfill dependencies. Must finish per-file inherited path crosswalk before choosing a single owner PR. |
| 3 | Order Management | #350 | MERGED | #344 superseded by fresh current-Staging port; #284 remains open for residual unique changes; #280 cutoff semantics unresolved. |
| 4 | Kitchen & Production | #317 | MERGED | #315/#303/#305 are superseded or inherited candidates; production-to-Finished-Goods E6 remains unproven. |
| 5 | Menu & Recipe | #286 | MERGED | #296 is acceptance coverage; #242–#245 carry Owner catalog/publication workflow. Consolidate source ownership by unique file delta. |
| 6 | Inventory & Warehouse | #314 | MERGED | #299–#302 are stacked predecessors absorbed into clean owner; #287 remains open for Owner-authorized tenant catalog mapping. |
| 7 | Procurement & Supplier | #318 | MERGED | #304 seven-migration disposition proven through #307; #307–#309 superseded by clean #318; #279/#288 supplier invoice/settlement residuals remain open. |
| 8 | Branch Operations | #105 | MERGED | Branch checklist implementation has later hardened migration source via #138/#141. Confirm all branch operation paths and runtime E6 before domain DONE. |
| 9 | Delivery & Fulfillment | #268 | MERGED | #250/#252 superseded; private proof bucket/retrieval migrations #248/#249 and #268 are canonical source chain. |
| 10 | CRM & Loyalty | UNASSIGNED | GAP | No single owner PR established by this provenance slice; discover and compare historical CRM files/branches before port. |
| 11 | Finance & Accounting | #342 | MERGED | #340/#341 superseded; historical Cash adjustment migration applied. Procurement AP/Finance predecessor PRs #281–#283 remain separate source deltas; E6 not proven. |
| 12 | HR & Workforce | #234 | MERGED | #237 is authenticated E2E coverage; #310 QA Finance provisioning contract path merged but actual provisioning job skipped. HR employee records remain 0. |
| 13 | Franchise & Expansion | UNASSIGNED | GAP | No canonical owner proven by the current PR inventory slice. |
| 14 | BI & Analytics | UNASSIGNED | GAP | No canonical owner proven by the current PR inventory slice. |
| 15 | Admin & Access Control | #349 | MERGED | #343 migration is byte-identical to #349 and is superseded; #343's stronger pgTAP test already exists on Staging with exact blob. #285 older default ACL SQL is semantically equivalent, not a second executable source. |
| 16 | SaaS Tenant Management | #321 candidate | BLOCKED | OIDC broker PR is 31 ahead/30 behind current Staging, migration timestamp is earlier than current Staging head, and manual acceptance has not run. Do not merge stale branch. |
| 17 | Integrations & Automation | #320 | MERGED | Read-only Midtrans status audit only; webhook/payment integrations and full E6 remain separate gaps. |
| 18 | Quality / Compliance / Security | #319 | MERGED | Canonical governance registry exists; it explicitly does not claim historical PR/workflow consolidation or E6 completion. |

## Canonical migration owner rules applied in this map

- One migration behavior must have one executable source path/version in Staging.
- Exact blob equality proves byte-identical source, not runtime acceptance.
- SQL comment/whitespace normalization is only a preliminary equivalence check; semantic changes must be reviewed explicitly.
- Timestamp-only filename corrections preserve the existing blob and never reapply SQL.
- Superseded historical migration files remain provenance references and must not be replayed as extra migrations.

## Release acceptance status

- Staging migration history and source parity: 163 rows after the four Order migrations; PR #351 filename parity merged.
- P01–P09: NOT RUN on current Staging HEAD with authenticated identities. Manual workflow dispatch is available in repository Actions but was not triggered from this execution.
- QA Finance Controller: provisioning job skipped; contract tests passed only.
- E6 data evidence: 7 orders / 21 order items; 0 Order timeline events, 0 notification outbox rows, 0 online idempotency rows; 0 requisitions, POs, receipts; 0 production batches/consumptions/outputs; 0 Finished Goods movements; 0 HR employee records; 166 Finance journal entries.
- These counts do not constitute E6 transaction reconciliation.

## Explicit non-claims

This owner map does not close the complete file-level provenance for #71–#344. The exact per-file ledger currently covers #71, #72, #75, #76, #103, PR #73 cleanup overlay docs, and all 52 migration paths from #74. The other non-migration files in #73/#74 and all remaining PRs still require blob/SQL/inherited-owner disposition.
