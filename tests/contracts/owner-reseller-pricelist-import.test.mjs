import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const erp = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("Owner reseller pricelist import is explicit and Owner-only", () => {
  assert.match(erp, /id="ownerResellerPriceImportPanel"/);
  assert.match(erp, /id="ownerResellerPriceEffectiveFrom"/);
  assert.match(erp, /id="importOwnerResellerPriceList"/);
  assert.match(erp, /if\(!isOwner\(\)\)/);
  assert.match(erp, /confirm\('Tambahkan 7 produk dan seluruh 39 tier harga reseller/);
});

test("Owner import includes all seven products and source price tiers", () => {
  for (const product of [
    "Peyek Kacang Kembang Goyang", "Akar Kelapa", "Sagoon Taro Keju",
    "Bola Salju", "Nastar", "Lidah Kucing Rainbow", "Rambutan Cookies"
  ]) assert.ok(erp.includes("name:'" + product + "'"), "missing " + product);
  for (const amount of [55000,50000,120000,105000,100000,95000,90000,85000,80000,75000,70000,65000,60000,115000]) {
    assert.ok(erp.includes(String(amount)), "missing tier price " + amount);
  }
});

test("Owner import maps reseller catalog before saving reseller-only central price tiers", () => {
  const start = erp.indexOf("const ownerResellerPriceList=");
  const end = erp.indexOf("$('reloadCustomerPrices').onclick", start);
  const block = erp.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.match(block, /admin-save-product/);
  assert.match(block, /erp-map-reseller-order-catalog/);
  assert.match(block, /admin-set-customer-price-tier/);
  assert.match(block, /customer_type:'reseller',scope:'central'/);
  assert.match(block, /unit_price_idr:null,is_active:true/);
  assert.match(block, /idempotency_key:'reseller-pricelist-v1:'/);
});

test("Reseller tiers use the highest reached minimum for the entire product quantity", () => {
  assert.match(erp, /maxQuantity=i\+1<item\.tiers\.length\?item\.tiers\[i\+1\]\[0\]-1:null/);
  assert.match(erp, /min_quantity:minQuantity,max_quantity:maxQuantity/);
  assert.match(erp, /Harga satuan dari tier minimum tertinggi yang tercapai untuk seluruh kuantitas produk/);
});

test("Owner import preserves tenant-bound server authorization and requires effective date and reason", () => {
  assert.match(erp, /admin-list-price-scopes/);
  assert.match(erp, /ownerResellerPriceEffectiveWib/);
  assert.match(erp, /reason.length<8/);
  assert.match(erp, /seller_tenant_id:sellerTenantId/);
  assert.match(erp, /await loadCustomerPriceView\(\);await loadOwnerCatalogView\(\)/);
});
