# Owner approval required before Staging Cookies price import

The four-Cookies manifest in `scripts/qa/owner-reseller-pricelist-import-staging.mjs` includes four standard buyer prices and 28 reseller quantity tiers. The manifest is not considered approved solely because it is committed in code or an arbitrary approval reference is entered at dispatch.

Before running the Staging import, the Owner must review the exact product names, four retail prices, and all 28 reseller tier prices, then set the protected GitHub Environment secret `RESELLER_PRICE_APPROVED_MANIFEST_SHA256` to this exact manifest digest:

`64b3ea7712cdfebeb357abc8070fe4327e32daa2b6e752d2170822947948944a`

The workflow also requires `confirm_staging_mutations=true`, an explicit effective timestamp with timezone, and an Owner approval reference. The import script recomputes the SHA-256 over the ordered product names, slugs, buyer prices, and all minimum-quantity/unit-price pairs; it refuses all catalog/price writes if the protected secret is absent or does not match.

The import creates four approved reseller catalog mappings, four `standard` price policies (minimum quantity 1, no maximum), and 28 `reseller` central quantity-tier policies. The highest reached reseller quantity tier applies to the entire quantity of that product. Each policy is written through the authenticated Platform Owner Edge Function action with effective date, reason, idempotency key, version, and audit actor.

Any edit to a product or price changes the checksum and requires renewed Owner approval. Until the protected secret is updated to the digest above and the Staging workflow is explicitly dispatched with mutation confirmation, do not run realistic Reseller price-boundary or Reseller E6 simulations against this manifest. Production is not in scope.
