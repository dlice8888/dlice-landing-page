# Kitchen Ticket → Production Batch Link — 2026-12-15

## Purpose

This migration closes the missing operational relation between each KDS ticket item and the production batch responsible for its product. It does not expose recipe/BOM contents to Kitchen users and does not change stock consumption rules.

## Database behavior

- Adds nullable `production_batch_id` to `kitchen_ticket_items`, indexed and FK-constrained to `production_batches`.
- Adds append-only `kitchen_ticket_production_link_events` for actor, branch, tenant, item, batch and idempotency evidence.
- Adds a database trigger that rejects cross-branch links, product/recipe mismatches, closed tickets, and products without an approved tenant catalog mapping.
- Adds a server-only SECURITY DEFINER RPC that checks service-role invocation, active tenant/branch scope, production permission and branch authorization.
- Batch links cannot be reassigned after initial link.
- Adds authenticated Edge action `erp-link-kitchen-ticket-item-production-batch`; actor ID comes from the verified session, never from request body.
- KDS ticket listing returns the batch link ID for traceability.

## Finished Goods and Inventory

Production completion continues to create `production_batch_outputs` and immutable `finished_goods_movements` through the existing completion trigger. PR #303 bridges those Finished Goods movements to Inventory v2 via its outbox after Inventory v2 migrations are deployed.

This change does not create stock, infer opening balances, or post raw-material consumption on sale. Raw-material consumption remains an Owner-authorized production completion operation.

## Validation and release

- Static contract runs in Free quality checks.
- pgTAP checks tenant/branch authorization, approved catalog mapping, product match, immutable linkage, RLS and server-only RPC.
- Disposable migration replay on exact PR head is required before merge.
- No Staging or Production migration/deployment is included in this PR.
- No authenticated E2E or E6 claim is made until Staging deployment, positive/negative actor tests, and ledger reconciliation pass.
