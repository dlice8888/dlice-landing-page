import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const erp = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("Owner-only pricing view is hidden from workforce roles", () => {
  assert.match(erp, /\['pricing','Harga Produk','catalog'\]/);
  assert.match(erp, /if\(item\[0\]==='pricing'\|\|item\[0\]==='catalog'\)return isOwner\(\)/);
  assert.match(erp, /<section id="pricingView" class="hidden">/);
});

test("Owner pricing UI supports Standard retail and Reseller quantity tiers", () => {
  assert.match(erp, /customerPriceType/);
  assert.match(erp, /value="standard">Pembeli biasa/);
  assert.match(erp, /value="reseller">Reseller/);
  assert.match(erp, /customerPriceMinQty/);
  assert.match(erp, /customerPriceMaxQty/);
  assert.match(erp, /customerPriceUnit/);
  assert.match(erp, /customerPriceFrom/);
  assert.match(erp, /customerPriceReason/);
});

test("Owner pricing UI uses server Edge actions and never writes price directly from browser", () => {
  assert.match(erp, /call\('admin-list-customer-price-policies'\)/);
  assert.match(erp, /call\('admin-set-customer-price-tier'/);
  assert.doesNotMatch(erp, /from\(['"]customer_price_policies['"]\)\.(insert|upsert|update)/);
});

test("pricing UI applies Asia Jakarta business time and defaults retail to one fixed tier", () => {
  assert.match(erp, /value\+':00\+07:00'/);
  assert.match(erp, /customerType==='standard'\?1:Number/);
  assert.match(erp, /customerType==='standard'\|\|!maxRaw\?null:Number/);
});
