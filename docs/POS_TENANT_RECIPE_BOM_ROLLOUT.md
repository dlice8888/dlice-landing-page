# POS Tenant Recipe BOM Rollout

Date: 2026-12-03

## Scope

Migration `20261203130000_pos_sale_tenant_recipe_bom_consumption.sql` introduces immutable per-sale-item recipe/BOM snapshots and a tenant-scoped stock consumer. It binds POS stock movements to the tenant product catalog, tenant recipe scope, effective-dated active BOM version, tenant inventory catalog, and approved UOM conversion.

## Safe transition behavior

- `tenants.settings.features.tenant_recipe_bom_enabled` is absent/false by default.
- While disabled, the existing legacy recipe-ingredient consumption remains in place; the new BOM helper returns `skipped=true`. This preserves existing staging POS behavior during catalog/BOM onboarding.
- When enabled, the legacy global recipe loop is skipped and the POS sale transaction consumes the tenant-scoped active BOM. Recipe snapshot, branch inventory decrement, and stock movements are committed atomically.
- Duplicate helper replay returns the existing immutable snapshot and does not decrement inventory or insert additional stock movements.
- The flag is tenant-specific; it does not change `TENANT_ISOLATION_RELEASED=false` or `PUBLIC_TENANT_ROUTING_RELEASED=false`.

## Enablement gate

Only Platform Owner may change the flag through `erp-set-tenant-recipe-bom-enforcement` / `set_tenant_recipe_bom_enforcement_atomic`. The database function verifies boolean `auth.users.raw_app_meta_data.platform_owner=true` and refuses enablement unless every active stock-tracked product available in the tenant has:

1. an active, approved tenant product catalog mapping;
2. an active tenant recipe scope;
3. an active effective-dated recipe and BOM version;
4. active tenant inventory mappings for every BOM ingredient; and
5. approved effective-dated UOM conversions where BOM and inventory base units differ.

Disablement remains available to Platform Owner and is audit logged. Do not enable the flag merely because the migration is applied or the preview is ready.

## POS cash finalization prerequisite

The current cash path preallocates one tender row inside `erp_create_pos_sale_idempotent`. The atomic order wrapper then calls `pos_record_tender_atomic` to finalize the receipt, Finance journal, audit and tender-idempotency record. The forward migration `20261203134000_pos_cash_preallocated_tender_finalization.sql` makes that RPC reuse only the exact single actor-bound preallocated cash row when no tender-finalization idempotency record exists; it does not add a second tender. The Edge Function now reads and validates that committed row instead of invoking the tender RPC a second time.

The disposable integration fixture checks exactly one cash tender, immutable receipt, Finance journal, audit event, tender-idempotency record and the expected drawer balance. Do not treat the source migration as applied until the disposable replay and staging authenticated E2E pass.

## Current staging disposition

Read-only inspection of QA-DLICE-A found the QA product mapping is `pending_approval` and inactive, with no tenant recipe scope and no tenant BOM version for the QA recipe. Therefore tenant BOM enforcement must remain disabled for this staging tenant until the catalog and recipe approval workflow is completed. No staging setting was changed by this PR.

The tenant recipe-change request and approval path preserves separation of duties: request and approval must be performed by different authorized actors. Do not bypass the tenant release gate or impersonate another actor to manufacture approval evidence.

## Evidence required before enabling

- Disposable migration replay passes.
- pgTAP contracts pass.
- Disposable BOM integration proves 50 g flour + 10 g sugar consumed exactly once and duplicate replay returns the same snapshot.
- Authenticated staging POS E2E confirms sale/tender/KDS/stock/cash reconciliation/shift close and audit evidence.
- Catalog and BOM readiness gate returns success for the intended tenant.
- Owner approval and audit event are present.
- Reconciliation proves stock movement totals match the immutable recipe snapshot.

Until all evidence exists, classify the tenant BOM workflow as PARTIAL and keep enforcement disabled.
