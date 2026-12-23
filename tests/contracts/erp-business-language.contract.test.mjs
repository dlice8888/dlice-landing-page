import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { translateDliceBusinessText } from "../../src/erp-business-language.mjs";

test("Indonesian business terminology translates static ERP navigation and headings",()=>{
  assert.equal(translateDliceBusinessText("Executive Command Center"),"Pusat Kendali Eksekutif");
  assert.equal(translateDliceBusinessText("POS & checkout"),"Kasir & Pembayaran");
  assert.equal(translateDliceBusinessText("Kitchen & production"),"Dapur & Produksi");
  assert.equal(translateDliceBusinessText("Inventory & warehouse"),"Persediaan & Gudang");
  assert.equal(translateDliceBusinessText("Procurement & supplier"),"Pengadaan & Pemasok");
  assert.equal(translateDliceBusinessText("Finance & accounting"),"Keuangan & Akuntansi");
  assert.equal(translateDliceBusinessText("HR & Workforce"),"SDM & Ketenagakerjaan");
  assert.equal(translateDliceBusinessText("Pending approval"),"Menunggu persetujuan");
  assert.equal(translateDliceBusinessText("Paid"),"Lunas");
});

test("translation is applied only to authored navigation labels and headings, not live record payloads",async()=>{
  const html=await readFile(new URL("../../erp.html",import.meta.url),"utf8");
  assert.ok(html.includes("esc(translateDliceBusinessText(label))"));
  assert.ok(html.includes("translateDliceBusinessText(views[view][0])"));
  assert.ok(html.includes("translateDliceBusinessText(views[view][1])"));
  assert.ok(html.includes("translateDliceBusinessText(value)"));
  assert.ok(!html.includes("applyDliceBusinessLanguage(document)"));
});
