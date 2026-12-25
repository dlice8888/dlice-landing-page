import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const importRunner = await readFile(new URL("../../scripts/qa/owner-reseller-pricelist-import-staging.mjs", import.meta.url), "utf8");
const boundaryRunner = await readFile(new URL("../../scripts/qa/reseller-price-boundary-staging.mjs", import.meta.url), "utf8");
const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");

test("Owner import uses existing authenticated Platform Owner identity and fixed Staging target", () => {
  assert.match(importRunner, /tokenForExistingUser/);
  assert.match(importRunner, /authUser\.app_metadata\?\.platform_owner, true/);
  assert.match(importRunner, /BASE_EXPECTED = "https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co"/);
  assert.match(importRunner, /action: "admin-save-product"/);
  assert.match(importRunner, /action: "erp-map-reseller-order-catalog"/);
  assert.match(importRunner, /action: "admin-set-customer-price-tier"/);
  assert.match(importRunner, /created_by, ownerUserId/);
});

test("Owner import manifest contains exactly four Cookies, four standard prices and 28 reseller tiers", () => {
  for (const product of ["Bola Salju", "Nastar", "Lidah Kucing Rainbow", "Rambutan Cookies"]) {
    assert.match(importRunner, new RegExp(product.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")));
  }
  for (const excluded of ["Peyek Kacang Kembang Goyang", "Akar Kelapa", "Sagoon Taro Keju"]) {
    assert.doesNotMatch(importRunner, new RegExp(excluded));
  }
  assert.match(importRunner, /assert\.equal\(priceList.length, 4\)/);
  assert.match(importRunner, /assert\.equal\(expectedTierCount, 28\)/);
  assert.match(importRunner, /buyerPrice/);
  assert.match(importRunner, /customer_type: "standard"/);
  assert.match(importRunner, /customer_type: "reseller"/);
  assert.match(importRunner, /mapping_status, "approved"/);
});

test("Reseller boundary runner covers all requested quantities and rejects invalid input", () => {
  for (const quantity of [1,2,3,9,10,24,25,49,50,99,100,499,500]) {
    assert.match(boundaryRunner, new RegExp(`\\b${quantity}\\b`));
  }
  assert.match(boundaryRunner, /invalidQuantities = \[0,-1,1\.5\]/);
  assert.match(boundaryRunner, /unit_price_idr: 1, line_total_idr: 1, price: 1/);
  assert.match(boundaryRunner, /reseller_order_price_snapshots/);
  assert.match(boundaryRunner, /idempotent_replay_verified: true/);
});

test("Manual mutation workflows are restricted to Staging and require explicit confirmation", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /confirm_owner_price_import/);
  assert.match(workflow, /confirm_reseller_price_boundaries/);
  assert.match(workflow, /CONFIRM_STAGING_MUTATIONS/);
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /inputs\.confirm_reseller_price_boundaries == true/);
  assert.match(workflow, /environment: staging/);
});

test("Owner reseller price import requires exact Owner-approved manifest checksum", () => {
  assert.match(importRunner, /RESELLER_PRICE_APPROVED_MANIFEST_SHA256/);
  assert.match(importRunner, /createHash\("sha256"\)/);
  assert.match(importRunner, /approvedManifestSha256, manifestSha256/);
  assert.match(workflow, /RESELLER_PRICE_APPROVED_MANIFEST_SHA256: \$\{\{ secrets\.RESELLER_PRICE_APPROVED_MANIFEST_SHA256 \}\}/);
});

test("Owner import and reseller boundary mutations use separate explicit manual confirmations", () => {
  assert.match(workflow, /confirm_owner_price_import:[\s\S]*?type: boolean[\s\S]*?default: false/);
  assert.match(workflow, /confirm_reseller_price_boundaries:[\s\S]*?type: boolean[\s\S]*?default: false/);
  assert.match(workflow, /owner-import:[\s\S]*?inputs\.confirm_owner_price_import == true/);
  assert.match(workflow, /resolver-boundaries:[\s\S]*?inputs\.confirm_reseller_price_boundaries == true/);
  assert.match(workflow, /quality-contracts:/);
  assert.match(workflow, /uses: \.\/\.github\/actions\/quality-suite/);
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_RESELLER_USER_ID/);
  assert.match(workflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /cancel-in-progress: false/);
});
