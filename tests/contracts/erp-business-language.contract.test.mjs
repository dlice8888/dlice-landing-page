import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { translateDliceBusinessText } from '../../src/erp-business-language.mjs';

test('professional Indonesian business language covers all operational domain labels', async()=>{
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/applyDliceBusinessLanguage\(document\)/);
 const samples=[
  ['Executive Command Center','Pusat Kendali Eksekutif'],
  ['POS & checkout','Kasir & Pembayaran'],
  ['Kitchen & production','Dapur & Produksi'],
  ['Inventory & warehouse','Persediaan & Gudang'],
  ['Procurement & supplier','Pengadaan & Pemasok'],
  ['Finance & accounting','Keuangan & Akuntansi'],
  ['HR & Workforce','SDM & Ketenagakerjaan'],
  ['CRM & Loyalty','Pelanggan & Loyalitas'],
  ['Delivery & Fulfillment','Pengiriman & Pemenuhan Pesanan'],
  ['Franchise & Expansion','Kemitraan & Pengembangan Cabang'],
  ['BI & analytics','Analisis & Laporan Bisnis'],
  ['SaaS Tenant Management','Pengelolaan Platform & Perusahaan'],
  ['Purchasing','Pengadaan'],
  ['Pending approval','Menunggu persetujuan'],
  ['Approved','Disetujui'],
  ['Paid','Lunas']
 ];
 for(const [source,expected] of samples)assert.equal(translateDliceBusinessText(source),expected,source);
});

test('reseller remains a distinct connected sales channel, not supplier procurement', async()=>{
 const prd=await readFile(new URL('../../docs/PRD_MASTER.md',import.meta.url),'utf8');
 assert.match(prd,/Akun Reseller/);
 assert.match(prd,/bukan pemasok/);
 assert.match(prd,/reseller_sales_orders/);
 assert.match(prd,/Pelanggan Umum/);
 assert.match(prd,/Pesanan Pembelian/);
 assert.match(prd,/Ruang Kerja Reseller/);
 assert.match(prd,/bukan salah satu dari 17 posisi karyawan HR/);
 const html=await readFile(new URL('../../erp.html',import.meta.url),'utf8');
 assert.match(html,/\['resellerOrders','Pesanan Reseller'/);
});
