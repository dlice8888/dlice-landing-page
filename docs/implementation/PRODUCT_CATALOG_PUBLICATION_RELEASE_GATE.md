# Domain 05 — Product Catalog Publication Release Gate

**Current state: server-side publication contract present; live ERP Owner UI remains preview-only.**

- The public product catalog is served through the Edge Function. Browser roles must not read the global `public.products` table directly.
- The migration `20261129170000_catalog_publication_active_product_guard.sql` reasserts RLS on `public.products`, revokes table and column privileges from PUBLIC/anon/authenticated, installs restrictive `products_deny_client_roles`, and grants the required SELECT privilege only to service_role.
- The atomic `publish_product_catalog` RPC is SECURITY INVOKER and service_role-only. It rejects inactive products and preserves the existing publication version, tenant and branch scope checks.
- The current Edge action is `erp-publish-tenant-product-catalog`, restricted to Platform Owner; it verifies active, non-QA products and active online-ready branches before invoking the RPC.
- ERP remains `ERP_PREVIEW_ONLY=true`; the current UI does not expose a live catalog publication panel or call the Edge action. Login/Auth remains deferred by Domain 15 #490.
- The Staging remote currently already has the restrictive products policy, but source migration provenance is missing. This migration is intentionally source-only until a protected read-only reconciliation and explicit Staging migration approval. It reasserts the remote policy without opening browser access.
- No hosted DDL, product activation, catalog publication, branch rollout, or business fixture was performed.
