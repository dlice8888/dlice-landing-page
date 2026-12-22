#!/usr/bin/env node
/**
 * Owner-authenticated, Staging-only import of the approved D'Lice reseller price list.
 * All writes go through the dlice-orders Edge Function with an existing Platform Owner
 * session. The service-role key is used only by the existing auth helper and read-only
 * post-write verification; it never writes catalog or price rows directly.
 */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { tokenForExistingUser, revokeLocalSession } from "../../tests/runtime/staging-passwordless-auth.mjs";
import { serviceRoleHeaders } from "../../tests/runtime/supabase-api-key.mjs";

const BASE_EXPECTED = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY || "";
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const ownerUserId = process.env.STAGING_OWNER_USER_ID || "";
const action = process.env.RESELLER_PRICE_ACTION || "preflight";
const effectiveFromRaw = process.env.RESELLER_PRICE_EFFECTIVE_FROM || "";
const reason = (process.env.RESELLER_PRICE_APPROVAL_REFERENCE || "").trim();
const approvedManifestSha256 = (process.env.RESELLER_PRICE_APPROVED_MANIFEST_SHA256 || "").trim().toLowerCase();
const confirmed = process.env.CONFIRM_STAGING_MUTATIONS === "true";
const edgeUrl = new URL(base + "/functions/v1/dlice-orders");

const priceList = [
  { name: "Bola Salju", slug: "bola-salju", buyerPrice: 100000, tiers: [[1,100000],[3,85000],[10,80000],[25,75000],[50,70000],[100,65000],[500,60000]] },
  { name: "Nastar", slug: "nastar", buyerPrice: 120000, tiers: [[1,120000],[3,105000],[10,100000],[25,95000],[50,90000],[100,85000],[500,80000]] },
  { name: "Lidah Kucing Rainbow", slug: "lidah-kucing-rainbow", buyerPrice: 115000, tiers: [[1,115000],[3,100000],[10,95000],[25,90000],[50,85000],[100,80000],[500,75000]] },
  { name: "Rambutan Cookies", slug: "rambutan-cookies", buyerPrice: 130000, tiers: [[1,130000],[3,115000],[10,110000],[25,105000],[50,100000],[100,95000],[500,90000]] },
];
const expectedTierCount = priceList.reduce((sum, product) => sum + product.tiers.length, 0);
assert.equal(priceList.length, 4);
assert.equal(expectedTierCount, 28);
const manifestSha256 = createHash("sha256")
  .update(JSON.stringify(priceList.map(({ name, slug, buyerPrice, tiers }) => ({ name, slug, buyerPrice, tiers }))))
  .digest("hex");

function assertEnvironment() {
  assert.equal(base, BASE_EXPECTED, "Refusing to operate outside the approved Staging project.");
  assert.equal(edgeUrl.origin, BASE_EXPECTED);
  assert.match(ownerUserId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
    "STAGING_OWNER_USER_ID must identify the existing Platform Owner.");
  assert.ok(publicKey && !publicKey.startsWith("sb_secret_"), "A public Supabase key is required.");
  assert.ok(serviceRoleKey, "Staging service-role key is required in the protected GitHub Environment.");
  assert.ok(["preflight", "import"].includes(action), "RESELLER_PRICE_ACTION must be preflight or import.");
  if (action === "import") {
    assert.equal(confirmed, true, "Set confirm_staging_mutations=true to import.");
    assert.ok(reason.length >= 8, "An Owner approval reference of at least 8 characters is required.");
    assert.ok(/(?:Z|[+-]\d{2}:\d{2})$/.test(effectiveFromRaw),
      "RESELLER_PRICE_EFFECTIVE_FROM must be ISO-8601 with an explicit timezone offset.");
    assert.ok(Number.isFinite(Date.parse(effectiveFromRaw)), "Effective date is invalid.");
    assert.match(approvedManifestSha256, /^[a-f0-9]{64}$/, "Owner-approved manifest SHA-256 secret is required.");
    assert.equal(approvedManifestSha256, manifestSha256,
      "Price manifest does not match the exact SHA-256 approved by the Owner; no catalog or price mutations may run.");
  }
}

const adminHeaders = () => ({
  ...serviceRoleHeaders(serviceRoleKey),
  accept: "application/json",
});
async function readRows(table, params) {
  const url = new URL(base + "/rest/v1/" + table);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const response = await fetch(url, { headers: adminHeaders(), signal: AbortSignal.timeout(20000) });
  const body = await response.json().catch(() => null);
  assert.equal(response.ok, true, `Read-only verification of ${table} failed HTTP ${response.status}.`);
  assert.ok(Array.isArray(body), `Read-only verification of ${table} returned invalid data.`);
  return body;
}
async function edge(token, payload) {
  const response = await fetch(edgeUrl, {
    method: "POST",
    headers: { apikey: publicKey, authorization: "Bearer " + token, "content-type": "application/json" },
    body: JSON.stringify(payload),
    signal: AbortSignal.timeout(30000),
    redirect: "manual",
  });
  const body = await response.json().catch(() => ({}));
  assert.equal(response.ok, true,
    `Owner action ${payload.action} failed HTTP ${response.status}: ${String(body.error || "no detail")}`);
  return body;
}

let ownerSession;
try {
  assertEnvironment();
  ownerSession = await tokenForExistingUser({
    baseUrl: base, publicKey, serviceRoleKey, userId: ownerUserId,
  });
  const authResponse = await fetch(base + "/auth/v1/user", {
    headers: { apikey: publicKey, authorization: "Bearer " + ownerSession.accessToken },
    signal: AbortSignal.timeout(20000),
  });
  const authUser = await authResponse.json().catch(() => ({}));
  assert.equal(authResponse.ok, true, "Supabase Auth did not validate the Owner session.");
  assert.equal(authUser.id, ownerUserId, "Authenticated user does not match STAGING_OWNER_USER_ID.");
  assert.equal(authUser.app_metadata?.platform_owner, true,
    "The authenticated identity must have app_metadata.platform_owner=true.");

  const profiles = await readRows("admin_profiles", {
    select: "user_id,role,is_active",
    user_id: "eq." + ownerUserId,
  });
  assert.equal(profiles.length, 1, "Exactly one Owner admin profile is required.");
  assert.equal(profiles[0].role, "owner");
  assert.equal(profiles[0].is_active, true);

  const scope = await edge(ownerSession.accessToken, { action: "admin-list-price-scopes" });
  assert.ok(scope.seller_tenant_id, "The D'Lice seller tenant was not resolved.");
  const current = await edge(ownerSession.accessToken, { action: "admin-list-products" });
  const bySlug = new Map((current.products || []).map((product) => [product.slug, product]));
  const resolved = [];
  for (let index = 0; index < priceList.length; index++) {
    const expected = priceList[index];
    let product = bySlug.get(expected.slug);
    if (product) {
      assert.equal(product.name, expected.name, `Existing product slug ${expected.slug} has a different name; refusing overwrite.`);
      assert.equal(product.is_active, true, `Existing product ${expected.slug} is inactive.`);
    } else if (action === "import") {
      const saved = await edge(ownerSession.accessToken, {
        action: "admin-save-product",
        name: expected.name,
        slug: expected.slug,
        description: "Produk Cookies D’Lice untuk pembeli dan reseller; harga ditentukan melalui kebijakan harga Owner.",
        category: "pastry",
        display_order: 200 + index,
        unit_price_idr: null,
        is_active: true,
        badge: null,
        image_path: null,
      });
      product = saved.product;
    } else {
      continue;
    }
    assert.ok(product?.id, `Product ${expected.slug} has no database ID.`);
    resolved.push({ ...expected, productId: product.id });
  }

  if (action === "import") {
    assert.equal(resolved.length, 4, "All four Cookies products must be resolved before mapping.");
    const effectiveFrom = new Date(effectiveFromRaw).toISOString();
    const evidenceReference = ("Owner-approved four-Cookies price manifest: " + reason).slice(0, 240);
    const mapped = await edge(ownerSession.accessToken, {
      action: "erp-map-reseller-order-catalog",
      seller_tenant_id: scope.seller_tenant_id,
      products: resolved.map((product) => ({
        product_id: product.productId,
        evidence_reference: evidenceReference,
      })),
    });
    assert.equal(mapped.ok, true);
    assert.equal(Number(mapped.catalog?.mapped_count), 4);

    let buyerWritten = 0;
    let written = 0;
    for (const product of resolved) {
      const buyerSaved = await edge(ownerSession.accessToken, {
        action: "admin-set-customer-price-tier",
        seller_tenant_id: scope.seller_tenant_id,
        customer_type: "standard",
        scope: "central",
        region_id: null,
        branch_id: null,
        product_id: product.productId,
        min_quantity: 1,
        max_quantity: null,
        unit_price_idr: product.buyerPrice,
        effective_from: effectiveFrom,
        effective_to: null,
        reason,
        idempotency_key: "standard-price-v1:" + product.slug + ":1:" + effectiveFrom,
      });
      assert.ok(buyerSaved.policy?.policyId, "Owner buyer price action did not return a policy ID.");
      buyerWritten++;
      for (let index = 0; index < product.tiers.length; index++) {
        const [minQuantity, unitPriceIdr] = product.tiers[index];
        const maxQuantity = index + 1 < product.tiers.length
          ? product.tiers[index + 1][0] - 1
          : null;
        const saved = await edge(ownerSession.accessToken, {
          action: "admin-set-customer-price-tier",
          seller_tenant_id: scope.seller_tenant_id,
          customer_type: "reseller",
          scope: "central",
          region_id: null,
          branch_id: null,
          product_id: product.productId,
          min_quantity: minQuantity,
          max_quantity: maxQuantity,
          unit_price_idr: unitPriceIdr,
          effective_from: effectiveFrom,
          effective_to: null,
          reason,
          idempotency_key: "reseller-pricelist-v1:" + product.slug + ":" + minQuantity + ":" + effectiveFrom,
        });
        assert.ok(saved.policy?.policyId, "Owner price action did not return a policy ID.");
        written++;
      }
    }
    assert.equal(buyerWritten, 4, "Exactly four standard buyer prices must be written.");
    assert.equal(written, 28, "Exactly 28 reseller quantity tiers must be written.");
  }

  const productRows = await readRows("products", {
    select: "id,slug,name,is_active,unit_price_idr",
    slug: "in.(" + priceList.map((product) => product.slug).join(",") + ")",
  });
  assert.equal(productRows.length, 4, "Expected exactly four Cookies product slugs.");
  const productIds = productRows.map((product) => product.id);
  const idFilter = "in.(" + productIds.join(",") + ")";
  const mappings = await readRows("tenant_product_catalog", {
    select: "tenant_id,product_id,is_active,mapping_status,mapped_by,approved_by",
    tenant_id: "eq." + scope.seller_tenant_id,
    product_id: idFilter,
  });
  assert.equal(mappings.length, 4, "Expected four reseller catalog mappings.");
  for (const mapping of mappings) {
    assert.equal(mapping.is_active, true);
    assert.equal(mapping.mapping_status, "approved");
    assert.equal(mapping.mapped_by, ownerUserId);
    assert.equal(mapping.approved_by, ownerUserId);
  }

  let policies = [];
  if (action === "import") {
    const effectiveFrom = new Date(effectiveFromRaw).toISOString();
    policies = await readRows("customer_price_policies", {
      select: "id,seller_tenant_id,customer_type,scope,product_id,min_quantity,max_quantity,unit_price_idr,effective_from,effective_to,version,idempotency_key,created_by",
      seller_tenant_id: "eq." + scope.seller_tenant_id,
      scope: "eq.central",
      product_id: idFilter,
    });
    const expectedBuyerByKey = new Map();
    for (const product of priceList) {
      expectedBuyerByKey.set("standard-price-v1:" + product.slug + ":1:" + effectiveFrom, product.buyerPrice);
    }
    const buyerPolicies = policies.filter((policy) => expectedBuyerByKey.has(policy.idempotency_key));
    assert.equal(buyerPolicies.length, 4, "Exactly four standard buyer price policies must be persisted.");
    for (const policy of buyerPolicies) {
      const product = productRows.find((row) => row.id === policy.product_id);
      assert.equal(policy.customer_type, "standard");
      assert.equal(product?.slug, policy.idempotency_key.split(":")[1]);
      assert.equal(Number(policy.min_quantity), 1);
      assert.equal(policy.max_quantity, null);
      assert.equal(Number(policy.unit_price_idr), expectedBuyerByKey.get(policy.idempotency_key));
      assert.equal(new Date(policy.effective_from).toISOString(), effectiveFrom);
      assert.equal(policy.effective_to, null);
      assert.equal(policy.created_by, ownerUserId);
    }
    const expectedByKey = new Map();
    for (const product of priceList) {
      for (let index = 0; index < product.tiers.length; index++) {
        const [minQuantity, unitPriceIdr] = product.tiers[index];
        const maxQuantity = index + 1 < product.tiers.length ? product.tiers[index + 1][0] - 1 : null;
        expectedByKey.set("reseller-pricelist-v1:" + product.slug + ":" + minQuantity + ":" + effectiveFrom,
          { slug: product.slug, minQuantity, maxQuantity, unitPriceIdr });
      }
    }
    const imported = policies.filter((policy) => expectedByKey.has(policy.idempotency_key));
    assert.equal(imported.length, 28, "Exactly 28 imported reseller price tiers must be persisted.");
    for (const policy of imported) {
      const expected = expectedByKey.get(policy.idempotency_key);
      const product = productRows.find((row) => row.id === policy.product_id);
      assert.equal(product?.slug, expected.slug);
      assert.equal(Number(policy.min_quantity), expected.minQuantity);
      assert.equal(policy.max_quantity === null ? null : Number(policy.max_quantity), expected.maxQuantity);
      assert.equal(Number(policy.unit_price_idr), expected.unitPriceIdr);
      assert.equal(new Date(policy.effective_from).toISOString(), effectiveFrom);
      assert.equal(policy.effective_to, null);
      assert.equal(policy.created_by, ownerUserId);
    }
  }

  const evidence = {
    status: "PASS",
    action,
    project_ref: "higoadrzxnhzbbwhdbmh",
    owner_authenticated: true,
    owner_platform_owner_claim: true,
    seller_tenant_id: "verified",
    product_count: productRows.length,
    mapping_count: mappings.length,
    buyer_price_count: action === "import" ? 4 : null,
    tier_count: action === "import" ? 28 : null,
    price_policy_count: action === "import" ? 32 : null,
    effective_from: action === "import" ? new Date(effectiveFromRaw).toISOString() : null,
    product_slugs: priceList.map((product) => product.slug),
    mutation_performed: action === "import",
    price_manifest_sha256: manifestSha256,
    approval_reference: action === "import" ? reason : null,
    verified_at: new Date().toISOString(),
  };
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/owner-reseller-pricelist-import.json", JSON.stringify(evidence, null, 2) + "\n");
  console.log(JSON.stringify(evidence));
} catch (error) {
  console.error("Owner reseller pricelist Staging acceptance failed:", String(error?.message || error));
  process.exitCode = 1;
} finally {
  if (ownerSession?.accessToken) {
    await revokeLocalSession({
      baseUrl: base, publicKey, accessToken: ownerSession.accessToken,
    }).catch(() => false);
  }
}
