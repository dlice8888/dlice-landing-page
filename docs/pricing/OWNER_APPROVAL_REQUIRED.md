# Owner approval required before Staging price import

The seven-product, 39-tier reseller manifest in `scripts/qa/owner-reseller-pricelist-import-staging.mjs` is not considered approved solely because it is committed in code or an arbitrary approval reference is entered at dispatch.

Before running the Staging import, the Owner must review the exact product names and every tier price, then set the protected GitHub Environment secret `RESELLER_PRICE_APPROVED_MANIFEST_SHA256` to this exact manifest digest:

`9eb4296a0745a39135f0e98dc3b83d4785fadbfece9acd3bfacd8a22020b78cb`

The workflow also requires `confirm_staging_mutations=true`, an explicit effective timestamp with timezone, and an Owner approval reference. The import script recomputes the manifest SHA-256 and refuses all catalog/price writes if the protected secret is absent or does not match.

The checksum covers the ordered product names, slugs, and all minimum-quantity/unit-price pairs. Any edit to a product or price changes the checksum and requires renewed Owner approval.

Until that approval is supplied, do not run realistic Reseller price-boundary or Reseller E6 simulations against this manifest. Existing Staging catalog and price rows remain unchanged.
