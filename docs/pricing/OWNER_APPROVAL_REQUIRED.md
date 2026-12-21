# Persetujuan Owner — harga empat produk Cookies D’Lice

Manifest impor Staging ini hanya mencakup empat produk Cookies dan 32 kebijakan harga: empat harga pembeli ecer serta 28 tier reseller. Produk di luar daftar ini tidak dibuat atau diubah.

Semua harga adalah per toples. Harga ecer sama dengan tier reseller minimum 1. Untuk reseller, tier minimum tertinggi yang tercapai berlaku untuk seluruh kuantitas produk yang sama.

| Produk | Ecer / Tier 1 | 3 | 10 | 25 | 50 | 100 | 500 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Bola Salju | Rp100.000 | Rp85.000 | Rp80.000 | Rp75.000 | Rp70.000 | Rp65.000 | Rp60.000 |
| Nastar | Rp120.000 | Rp105.000 | Rp100.000 | Rp95.000 | Rp90.000 | Rp85.000 | Rp80.000 |
| Lidah Kucing Rainbow | Rp115.000 | Rp100.000 | Rp95.000 | Rp90.000 | Rp85.000 | Rp80.000 | Rp75.000 |
| Rambutan Cookies | Rp130.000 | Rp115.000 | Rp110.000 | Rp105.000 | Rp100.000 | Rp95.000 | Rp90.000 |

Protected GitHub Environment secret `RESELLER_PRICE_APPROVED_MANIFEST_SHA256` harus berisi checksum:

`701bb6aa6aa23b5df93215b32e2ad3510d5f3bbb544457fc60c603a0ece9dbeb`

Workflow mensyaratkan `confirm_staging_mutations=true`, timestamp efektif ISO-8601 dengan zona waktu eksplisit, dan referensi persetujuan Owner. Script menghitung ulang checksum dan menolak mutasi jika secret tidak cocok.

Semua penulisan katalog dan harga dilakukan melalui Edge Function dengan sesi Platform Owner; tidak ada INSERT/UPDATE langsung melalui SQL/REST. Setiap kebijakan mencatat identitas Owner, versi, masa berlaku, alasan, dan idempotency key. Workflow tidak mengaktifkan public tenant routing, tidak mengubah cabang online, tidak membuat transaksi, dan tidak mengubah Production.
