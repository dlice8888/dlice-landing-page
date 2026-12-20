# PRD Master — D’lice (Backlog Terkonsolidasi)

**Status:** Acuan pekerjaan lanjutan yang disetujui; kebutuhan tambahan dari diskusi 18 Oktober 2026 digabungkan.  
**Repository:** https://github.com/dlice8888/dlice-landing-page  
**Website produksi:** https://dlice.vercel.app/  
**Baseline kode yang diperiksa sebelumnya:** `main` — `52564183aada7cd7cd20e25758bdf961aa1905f1`  
**Dokumen ini:** Memuat keputusan dan backlog yang diketahui. Status implementasi harus diverifikasi pada kode produksi dan layanan aktif; penulisan PRD tidak berarti fitur sudah diterapkan.

## 1. Temuan rekonsiliasi dan baseline

### Sudah tersedia pada kode landing page yang diaudit — jangan dibuat ulang tanpa alasan
- Landing page responsif dengan hero, katalog menu, cerita/kemasan, lokasi, dan footer.
- Aset logo serta foto menu/kemasan yang dirujuk dari repository.
- Pemilihan beberapa menu sekaligus beserta jumlahnya.
- Form memuat nama, tanggal, rentang waktu, metode penerimaan, alamat delivery bersyarat, catatan, dan ringkasan pesanan.
- Pesan order dibangun di browser dan diteruskan ke WhatsApp.
- Tautan Google Maps dan QR website beserta tombol unduh.
- Bagian “Belum yakin menu?” sudah dihapus pada commit `52564183aada7cd7cd20e25758bdf961aa1905f1`.

### Batasan audit sebelumnya
- Vercel pernah menunjukkan deployment produksi `READY`, domain `dlice.vercel.app`, dan commit yang sama dengan `main` pada saat audit.
- Repository yang diperiksa berupa landing page statis satu file HTML; alur order saat itu membangun pesan WhatsApp di browser.
- Supabase project `dlice-production`, region Singapore (`ap-southeast-1`), ref `gdjlkrmlsurcdbwnmqgg`, status saat audit `ACTIVE_HEALTHY`.
- Dua migration awal dan skema tabel privat dengan RLS sudah tercatat. Akses `anon`/`authenticated` ke tabel operasional dicabut; operasi aplikasi harus lewat backend tepercaya.
- URL project dan publishable key pernah dikonfigurasi sebagai environment variables Vercel untuk Production, Preview, dan Development. Konfigurasi environment tidak membuktikan frontend/backend sudah terintegrasi.
- Pada audit sebelumnya belum ada data produk, harga, kapasitas, admin, atau pesanan yang dimasukkan. Belum ada API/Edge Function pemesanan, upload bukti, panel admin, atau integrasi frontend end-to-end yang terverifikasi.
- RLS tanpa policy pada tabel privat disengaja untuk menolak akses langsung dari client pada tahap awal. Backend harus menggunakan jalur server-side tepercaya dan diuji ulang keamanannya.
- Jangan mengasumsikan kondisi historis tersebut masih sama: audit ulang branch, commit, database, fungsi, environment, dan deployment sebelum implementasi.

## 2. Tujuan produk
Mengubah formulir pemesanan saat ini menjadi alur penjualan yang konsisten dari pilihan menu, simulasi total, konfirmasi struk, pembayaran manual, verifikasi admin, status operasional, pelacakan pelanggan, dan notifikasi WhatsApp—dengan data persisten serta validasi server-side.

## 3. Pengalaman pelanggan: pemilihan menu, total langsung, dan konfirmasi struk

### 3.1 Kalkulasi langsung saat kuantitas berubah
- Total simulasi harus langsung terlihat setelah pelanggan memilih menu dan mengisi/mengubah jumlah; pelanggan tidak perlu menekan tombol “Buat Pesanan” untuk mengetahui total.
- Setiap perubahan kuantitas, penambahan/penghapusan menu, atau perubahan pilihan yang memengaruhi harga harus langsung memperbarui subtotal per item, total produk, dan ringkasan di seluruh komponen yang relevan.
- Perhitungan UI harus reaktif dan tidak bergantung pada nilai lama yang hanya diperbarui saat submit.
- Harga satuan harus berasal dari data produk yang aktif. Server menghitung ulang harga dan total saat membuat/memperbarui pesanan; jangan mempercayai total yang dikirim browser.
- Jika total berubah setelah struk dikonfirmasi, konfirmasi sebelumnya menjadi tidak berlaku dan pelanggan harus melihat serta menyetujui struk versi terbaru sebelum melanjutkan pembayaran.
- Tampilkan dengan jelas bahwa simulasi total adalah harga produk. Ongkos delivery dari pihak ketiga tidak termasuk total pembayaran produk ke D’lice.

### 3.2 Pop-up struk wajib pada langkah pembayaran dan upload bukti
- Tampilkan modal/pop-up struk pada dua titik wajib: (1) sebelum pelanggan menyetujui pesanan/melanjutkan ke pembayaran, dan (2) sekali lagi saat pelanggan akan mengunggah bukti pembayaran atau mengirim konfirmasi bahwa pembayaran dilakukan. Pop-up kedua adalah pemeriksaan terakhir sebelum bukti dikaitkan ke pesanan.
- Struk mencakup ID/nomor order, nama dan nomor WhatsApp pelanggan, setiap nama menu, jumlah, harga satuan, subtotal item, total harga produk, tanggal/waktu yang diminta, metode penerimaan, alamat jika delivery, catatan, dan versi/waktu ringkasan.
- Pada setiap pop-up, pelanggan harus secara eksplisit mencentang/menekan tombol konfirmasi bahwa rincian, jumlah, dan total benar. Tombol upload bukti/pembayaran tidak boleh aktif sebelum konfirmasi struk pada versi terbaru.
- Jika pelanggan menutup/membatalkan pop-up, jangan lanjutkan ke pembayaran/upload bukti seolah-olah sudah disetujui.
- Jika kuantitas/menu atau detail yang memengaruhi pesanan diubah kapan pun—termasuk setelah struk pertama disetujui, saat pelanggan sudah memilih metode pembayaran, atau ketika berada di layar upload bukti—tandai persetujuan dan struk lama sebagai kedaluwarsa, hitung ulang total, tampilkan struk versi baru, dan wajibkan persetujuan ulang. Jangan menerima/mengaitkan bukti pembayaran ke snapshot yang sudah kedaluwarsa.
- Pesanan, metode pembayaran, instruksi rekening/QRIS yang ditampilkan, bukti pembayaran, dan pembayaran harus merujuk ke snapshot/version yang konsisten. Server wajib menolak unggahan/konfirmasi bila versi struk sudah berubah atau harga total tidak cocok.
- Simpan riwayat perubahan/snapshot, versi struk, waktu dan hasil persetujuan pelanggan agar admin dapat mengetahui rincian mana yang dikonfirmasi sebelum pembayaran dan sebelum upload bukti.

### 3.3 Tombol akhir dan WhatsApp admin
- Setelah semua langkah pelanggan selesai—rincian dikonfirmasi, metode pembayaran dipilih, instruksi bank/QRIS ditampilkan sesuai pilihan, dan bukti pembayaran wajib berhasil diunggah serta terkait dengan order—tombol aksi paling bawah mengirim/membuka WhatsApp admin dengan satu pesan order yang dirangkai otomatis. Jika desain produk memerlukan pesan awal sebelum bukti pembayaran, pesan itu harus diberi label sebagai order menunggu pembayaran; jangan menyatakan pembayaran lunas.
- Pesan memuat ID order, nama dan nomor pelanggan, rincian semua menu dan kuantitas, harga satuan/subtotal, total produk, metode pembayaran yang dipilih, tanggal/waktu, metode penerimaan, alamat jika delivery, catatan, serta status bukti pembayaran (jika sudah diunggah).
- Gunakan ID order yang sama dengan database, struk, pembayaran, dan panel admin.
- Pesan WhatsApp adalah notifikasi/kanal komunikasi, bukan sumber kebenaran transaksi. Kegagalan membuka WhatsApp tidak boleh menghapus order yang sudah tersimpan.
- Hindari membuat pesanan duplikat saat pelanggan menekan tombol berkali-kali atau membuka ulang WhatsApp; gunakan operasi server-side yang idempoten.

## 4. Identitas dan data pesanan
- Nomor WhatsApp pelanggan wajib diisi dan divalidasi.
- Buat pencatatan pesanan persisten, bukan hanya teks pesan yang dibuka di WhatsApp.
- Simpan snapshot nama menu, jumlah, harga satuan, subtotal, total harga produk, versi struk yang disetujui, tanggal/waktu yang diminta, metode penerimaan, alamat jika delivery, catatan, metode pembayaran, dan waktu pembuatan/pembaruan.
- ID order/transaksi harus unik dan konsisten pada UI pelanggan, struk, database, bukti pembayaran, admin, dan WhatsApp.
- Format ID yang diminta: `DLC-dd/mm/yyyy-xxxxx` (contoh ilustratif: `DLC-18/10/2026-00001`). Implementasi harus menjamin keunikan dan menghindari race condition; tetapkan secara konsisten bagaimana tanggal dan urutan dibuat.
- Validasi harga, jumlah, tanggal, ketersediaan, total, perubahan versi struk, dan hak akses di server.

## 5. Pembayaran manual

Metode yang disepakati hanya:
- Transfer bank.
- QRIS D’lice.

Cash tidak digunakan. Jangan menambahkan gateway atau metode lain tanpa keputusan baru dari Owner.

### 5.1 Pengaturan pembayaran di akun Owner
- Sediakan bagian pengaturan pembayaran khusus Owner.
- Owner dapat mengisi dan memperbarui nama bank, nama pemilik rekening, nomor rekening, serta petunjuk transfer yang diperlukan.
- Owner dapat mengunggah/mengganti gambar QRIS dan melihat pratinjau sebelum menyimpan.
- Perubahan data rekening atau QRIS harus tersimpan persisten dan ditampilkan pada checkout pelanggan sesuai metode yang dipilih.
- Jika pelanggan memilih transfer bank, tampilkan detail rekening terbaru yang aktif; jika memilih QRIS, tampilkan gambar QRIS terbaru yang aktif. Setelah pilihan metode dibuat, tampilkan instruksi pembayaran yang sesuai dan ulangi pop-up struk pada langkah upload bukti. Tombol upload harus memastikan metode dan versi struk masih cocok.
- Hanya Owner yang boleh mengubah/mengunggah informasi rekening dan QRIS; staf admin biasa tidak boleh mengubahnya kecuali izin eksplisit ditambahkan kemudian.
- Gunakan penyimpanan file yang aman, validasi tipe/ukuran berkas, dan akses publik hanya untuk aset QRIS yang memang dimaksudkan untuk dilihat pelanggan. Jangan simpan rahasia di frontend.
- Simpan snapshot metode dan instruksi pembayaran yang dipakai pada saat order dibuat/dikonfirmasi, atau versi konfigurasi pembayaran yang bisa diaudit, sehingga perubahan pengaturan Owner tidak mengubah diam-diam instruksi transaksi lama.
- Jika detail pembayaran berubah saat checkout berlangsung, tampilkan instruksi aktif yang terbaru sebelum pelanggan membayar dan pastikan order menyimpan versi yang sesuai.

### 5.2 Bukti dan verifikasi
- Pelanggan wajib mengunggah bukti pembayaran untuk alur pembayaran manual.
- Upload bukti tidak otomatis menandai pembayaran lunas.
- Admin memeriksa transaksi melalui sumber tepercaya lalu menetapkan hasil verifikasi.
- Status pembayaran: `unpaid`, `pending_verification`, `paid`, `rejected`, dan `refunded`. Gunakan `refunded` hanya setelah pengembalian dana benar-benar diproses.
- Catat admin, waktu, metode, referensi yang relevan, bukti, dan riwayat perubahan status.
- Upload ulang bukti harus memperbarui/menambah bukti untuk pembayaran yang sama sesuai desain audit; jangan menciptakan record pembayaran duplikat hanya karena pelanggan memperbaiki unggahan.
- Pembayaran, snapshot struk, reservasi, dan order harus konsisten saat ada percobaan ulang, keterlambatan, atau event duplikat.

## 6. Batas pemesanan dan kapasitas
- Zona waktu operasional: `Asia/Makassar` (WITA).
- Batas pemesanan untuk hari yang sama: pukul 18.00 WITA.
- Terapkan kapasitas per produk dan tanggal serta cegah overbooking ketika checkout berlangsung bersamaan.
- Reservasi checkout berlangsung 15 menit.
- Jika pelanggan menyatakan sudah membayar atau mengirim bukti sebelum 15 menit berakhir, tahan kapasitas sampai admin menyelesaikan verifikasi.
- Jika tidak ada pernyataan pembayaran maupun bukti dalam 15 menit, lepaskan reservasi.
- Jika pembayaran terlambat atau kapasitas telah penuh saat verifikasi, arahkan kasus ke admin untuk penyelesaian sesuai kebijakan.
- Pisahkan status reservasi, pembayaran, dan operasional pesanan. Catat waktu reservasi, kedaluwarsa, penahanan lanjutan, dan pelepasan.
- Informasi kapasitas publik hanya menampilkan ketersediaan yang aman; jangan membuka data pelanggan.

## 7. Panel staf admin, konfirmasi pembayaran, dan komunikasi pelanggan

### 7.1 Verifikasi dan konfirmasi pembayaran
- Staf admin yang memiliki izin dapat melihat pesanan dan bukti pembayaran serta menerima/menolak hasil verifikasi berdasarkan pemeriksaan yang sah.
- Setelah pembayaran terverifikasi, staf wajib melakukan aksi konfirmasi pelanggan dari panel admin. Konfirmasi wajib berisi status pembayaran terverifikasi, nomor order, jumlah yang diterima, metode pembayaran, waktu verifikasi, dan ringkasan pesanan.
- Konfirmasi pembayaran wajib menyertakan tutorial singkat cara memeriksa progress order melalui halaman tracking D’lice dengan alur yang familiar seperti aplikasi ojek online/perusahaan logistik: buka tautan unik atau masukkan kode tracking, lihat status terakhir, waktu pembaruan, dan arti tahapan berikutnya.
- Sertakan tautan/kode pelacakan unik yang sulit ditebak, langkah singkat membuka tautan atau memasukkan kode, dan arti status pesanan yang relevan.
- Urutan wajib: (1) staf menyelesaikan verifikasi pembayaran, (2) sistem menyiapkan konfirmasi pembayaran beserta tutorial tracking dan tautan/kode order, (3) staf mengirim atau menjalankan aksi kirim konfirmasi ke pelanggan, (4) hasil kirim dicatat, baru (5) panel mengizinkan staf melanjutkan/memperbarui status operasional ke tahap berikutnya. Jika pengiriman gagal, status kegagalan harus terlihat dan tersedia retry; jangan diam-diam melewati kewajiban konfirmasi atau mengubah pembayaran menjadi tidak valid.
- Saat staf hendak melanjutkan ke status operasional berikutnya, tampilkan ringkasan status dan konfirmasi ulang tindakan staf sebelum menyimpan perubahan. Catat aktor, waktu, status sebelum/sesudah, serta alasan jika perubahan khusus/pengecualian dilakukan. Pelanggan menerima konfirmasi pembayaran wajib satu kali setelah pembayaran terverifikasi; notifikasi untuk setiap perubahan status operasional tetap mengikuti kebijakan notifikasi yang disetujui dan tidak dikirim otomatis untuk semua status tanpa keputusan baru.
- Simpan status notifikasi dan waktu/aktor yang mengirim. Retry harus idempoten agar pelanggan tidak menerima duplikat yang tidak perlu.
- Jangan mengirim WhatsApp otomatis untuk setiap perubahan status operasional kecuali disetujui kemudian; persyaratan yang ada adalah satu konfirmasi setelah pembayaran terverifikasi, berisi instruksi tracking.

### 7.2 Peran dan hak akses
- Peran yang direncanakan: `owner` dan `sales_admin`/staf admin.
- Owner memiliki akses penuh, termasuk pengaturan rekening dan QRIS serta manajemen akun staf.
- Staf hanya dapat melakukan tindakan operasional sesuai izin; staf tidak boleh mengubah pengaturan pembayaran Owner.
- Terapkan otorisasi di server/database, bukan hanya dengan menyembunyikan elemen antarmuka.
- Simpan audit log untuk tindakan administratif penting, termasuk verifikasi pembayaran, perubahan status, perubahan pengaturan pembayaran, dan pengelolaan akun.

## 8. Status pesanan dan pelacakan
Status operasional dipisahkan dari status pembayaran:
- `received`
- `confirmed`
- `preparing`
- `ready_for_pickup`
- `waiting_for_courier`
- `in_delivery`
- `completed`
- `cancelled`
- `delivery_issue`

- Setiap perubahan mencatat waktu dan aktor.
- Pelacakan pelanggan memakai kode/tautan unik yang sulit ditebak dan hanya menampilkan informasi minimum untuk order miliknya.
- Halaman pelacakan menunjukkan nomor order, ringkasan status, waktu pembaruan terakhir, dan urutan tahap yang sudah/akan dilalui dengan bahasa sederhana.
- Tidak diperlukan pelacakan GPS langsung.
- Jangan izinkan staf melompati tahapan tanpa validasi/otorisasi dan pencatatan alasan bila diperlukan.

## 9. Aturan delivery
- Pelanggan dapat memesan ojek online sendiri atau meminta D’lice membantu memesankannya.
- Jika D’lice membantu pemesanan, ongkos dibayar pelanggan langsung kepada pengemudi/penyedia layanan.
- Ongkos delivery terpisah dari harga produk dan tidak termasuk total pembayaran produk kepada D’lice.
- Jangan menjanjikan tarif tetap sebelum tarif aktual diketahui.
- Alamat delivery wajib diisi; status pengantaran terpisah dari status pembayaran.

## 10. WhatsApp setelah pembayaran
- Pertahankan notifikasi order awal yang sudah ada dan lengkapi dengan nomor order, nomor pelanggan, rincian item, harga, tanggal/waktu, metode penerimaan, alamat jika delivery, catatan, metode pembayaran, dan status bukti.
- Kirim satu konfirmasi setelah pembayaran terverifikasi, termasuk petunjuk tracking seperti dijelaskan di bagian 7.
- Jangan mengirim pesan otomatis untuk setiap perubahan status operasional.
- Sediakan pencatatan hasil pengiriman dan retry idempoten.
- Kegagalan notifikasi tidak boleh membatalkan atau menghilangkan order.
- Pesan WhatsApp ke admin dan konfirmasi WhatsApp ke pelanggan merupakan dua pesan dengan penerima dan tujuan berbeda; keduanya harus menggunakan nomor order yang sama.

## 11. Ulasan Google Maps
- Jika akses resmi dan ketentuan penggunaan memungkinkan, tampilkan carousel ulasan yang bergerak ke kiri dan hanya berisi ulasan bintang lima.
- Verifikasi sumber data, izin penggunaan, ketersediaan API, dan batas teknis sebelum implementasi. Jangan mengandalkan scraping yang tidak diizinkan.

## 12. Audit teknis wajib sebelum implementasi
1. Periksa repository, branch `main`, commit terbaru, dan deployment produksi aktual.
2. Cocokkan skema tabel, migrasi, kebijakan RLS, Storage, dan Edge Functions Supabase dengan PRD.
3. Periksa apakah ada implementasi backend di luar repository dan tentukan sumber data order yang menjadi acuan.
4. Pastikan secret tidak terekspos di frontend dan semua operasi penting divalidasi server-side.
5. Jangan membuat ulang tabel/fungsi yang sudah ada tanpa audit.
6. Pastikan data produk/harga, setting pembayaran Owner, order, bukti, role, dan tracking memiliki relasi serta aturan akses yang benar.
7. Uji alur end-to-end dari perubahan kuantitas sampai pembayaran, notifikasi, dan pelacakan.
8. Periksa keamanan upload bukti dan QRIS, idempotensi, race condition, akses lintas pelanggan, dan audit log.

## 13. Kriteria penerimaan
- Total simulasi berubah segera setiap kali menu/kuantitas berubah tanpa perlu submit.
- Pop-up struk wajib muncul sebelum lanjut ke pembayaran dan sekali lagi tepat sebelum upload bukti pembayaran; keduanya harus menampilkan rincian dan total terkini serta meminta persetujuan eksplisit.
- Perubahan kuantitas/menu setelah persetujuan membatalkan persetujuan lama dan mewajibkan pop-up struk versi baru, termasuk bila pelanggan sudah berada di layar upload bukti.
- Instruksi transfer bank atau QRIS yang terlihat cocok dengan metode yang dipilih dan dengan versi transaksi yang sedang dikonfirmasi.
- Struk konfirmasi menunjukkan rincian dan total terkini; perubahan setelah konfirmasi mewajibkan konfirmasi struk versi baru.
- Harga yang tersimpan dan dibayar cocok dengan snapshot struk yang disetujui, serta divalidasi ulang di server.
- Order persisten memiliki ID DLC yang sama di struk, database, pembayaran, panel admin, tracking, dan WhatsApp.
- Tombol akhir mengirim pesan WhatsApp admin dengan seluruh detail penting dan tidak menggandakan order.
- Owner dapat mengubah nomor rekening dan mengunggah/mengganti QRIS; checkout menampilkan instruksi sesuai metode pembayaran yang dipilih.
- Pengaturan pembayaran hanya dapat diubah oleh Owner dan riwayat/versinya dapat diaudit.
- Bukti pembayaran wajib, tetapi tidak otomatis menandai lunas.
- Setelah pembayaran terverifikasi, staf wajib mengirim konfirmasi pembayaran beserta tutorial tracking sebelum status operasional dapat diteruskan; setiap perubahan status oleh staf juga memerlukan konfirmasi ulang tindakan di panel dan audit log.
- Reservasi 15 menit, penahanan setelah pernyataan/bukti sebelum tenggat, pelepasan reservasi, dan kasus pembayaran terlambat berjalan konsisten.
- Kapasitas tidak terlampaui pada checkout bersamaan.
- Status pembayaran dan status operasional terpisah.
- Pelanggan hanya dapat melihat tracking order yang berhak diakses.
- Admin dapat mengelola status sesuai izin dengan audit trail.
- Kasus kapasitas penuh, pembayaran terlambat, pembatalan, refund, notifikasi gagal, dan retry telah diuji.
- Tidak ada data pelanggan, token tracking, atau secret yang terbuka untuk publik.

## 14. Skenario QA minimum
- Mengubah kuantitas dari bagian atas form memperbarui total di semua bagian terkait.
- Mengubah kuantitas setelah struk muncul—termasuk pada layar upload bukti—membatalkan persetujuan lama dan memunculkan struk terbaru.
- Melewati pop-up struk pada langkah upload bukti harus dicegah.
- Memilih transfer bank menampilkan rekening aktif; memilih QRIS menampilkan gambar QRIS aktif.
- Staf tidak dapat melanjutkan status operasional setelah verifikasi pembayaran sampai aksi konfirmasi pelanggan dan tutorial tracking dijalankan; kegagalan kirim harus tercatat.
- Sebelum perubahan status operasional disimpan, staf harus mengonfirmasi ulang tindakan dan perubahan tercatat dalam audit log.
- Mengirim pembayaran/bukti untuk snapshot struk yang sudah usang ditolak atau diarahkan ke konfirmasi ulang.
- Checkout bersamaan untuk kapasitas produk/tanggal yang hampir penuh.
- Reservasi kedaluwarsa tanpa aktivitas pembayaran.
- Pelanggan menyatakan/mengirim bukti sebelum 15 menit, lalu admin memverifikasi sesudahnya.
- Pembayaran terlambat ketika kapasitas sudah penuh.
- Bukti tidak valid, ditolak, upload ulang, serta refund yang belum/sudah diproses.
- Mengubah rekening atau QRIS sebagai Owner dan memverifikasi pilihan metode yang dilihat pelanggan.
- Staf mencoba mengubah rekening/QRIS dan harus ditolak.
- WhatsApp admin/pelanggan gagal lalu dicoba ulang tanpa order/notifikasi duplikat.
- Pelanggan mencoba mengakses tracking milik pelanggan lain.
- Hak akses staf dibandingkan dengan Owner.
- Pemesanan melewati batas pukul 18.00 WITA pada hari yang sama.

## 15. Batas perubahan
Dokumen ini adalah backlog dan kontrak kebutuhan. Menambahkan persyaratan ke PRD tidak berarti kode aplikasi, skema Supabase, atau deployment telah berubah. Setiap implementasi harus mengikuti audit baseline, perubahan sekecil yang diperlukan, pengujian, serta verifikasi produksi.


---

# Lampiran Arsitektur Terpadu — Master PRD v2
**Tanggal keputusan:** 20 Desember 2026  
**Status:** Penyempurnaan arsitektur; tidak menggantikan atau menghapus kebutuhan lama.

## 16. Arah Produk dan Prinsip Arsitektur

D’Lice adalah **Integrated FnB Business Operating System** untuk mengelola kegiatan usaha makanan dan minuman dari pelanggan, penjualan, produksi, persediaan, pengadaan, keuangan, sumber daya manusia, pelanggan, hingga pengendalian perusahaan dan cabang.

Arah pengembangan mengambil:
- pendekatan ERP modular dan terintegrasi sebagai referensi dari Odoo;
- kemudahan administrasi bisnis Indonesia sebagai referensi dari Mekari;
- arsitektur SaaS multi-tenant dan multi-cabang sebagai fondasi;
- satu aplikasi ERP dengan workspace sesuai posisi/jabatan, uraian pekerjaan, peran, dan cakupan kewenangan;
- integrasi POS, Pengelolaan Pesanan, Dapur dan Produksi, Menu dan Resep, Persediaan, Pengadaan, Pengiriman, Keuangan, SDM, Pelanggan, Analitik, dan Pusat Kendali Eksekutif.

D’Lice bukan kumpulan aplikasi departemen yang hanya disatukan oleh dashboard. Setiap bagian tetap memiliki tanggung jawab yang jelas, tetapi proses bisnis, data, dan pengendaliannya saling terhubung.

## 17. Struktur Aplikasi

1. **Landing Page** — situs publik, informasi produk, pemasaran, dan pemesanan pelanggan umum.
2. **Login Page** — halaman masuk pengguna yang berwenang.
3. **ERP Application** — satu aplikasi operasional dengan satu kerangka utama dan workspace sesuai pekerjaan.

Workspace bukan aplikasi terpisah. Pemilihan workspace saat pratinjau hanya untuk meninjau tampilan dan tidak memberikan hak operasional.

### 17.1 Pratinjau Workspace
- Pratinjau menggunakan data contoh sintetis.
- Pratinjau tidak membaca data pelanggan, transaksi, persediaan, keuangan, atau data operasional lainnya.
- Pratinjau tidak membuat sesi pengguna dan tidak memberikan kewenangan.
- Pilihan workspace mengikuti master posisi SDM yang telah disahkan.
- Posisi yang tidak dikenal tidak boleh memperoleh akses operasional.

## 18. Prinsip Multi-Perusahaan dan Multi-Cabang

- Satu platform dapat melayani banyak perusahaan/tenant.
- Setiap tenant dapat mempunyai wilayah dan banyak cabang.
- Setiap data dan transaksi memiliki kepemilikan perusahaan dan cakupan cabang yang jelas.
- Pengguna hanya dapat melihat dan melakukan tindakan sesuai keanggotaan, posisi/peran, hak tindakan, dan penugasan wilayah/cabang.
- Pemilik Platform berbeda dari Pemilik Perusahaan/Tenant.
- Laporan konsolidasi hanya menampilkan cakupan yang memang menjadi kewenangan pengguna.
- Batas tenant dan cabang berlaku konsisten pada transaksi, persediaan, pengadaan, keuangan, SDM, pelanggan, laporan, penyimpanan dokumen, dan integrasi.

## 19. Workspace, Posisi, Peran, dan Kewenangan

Workspace mengikuti posisi dan uraian pekerjaan. Posisi menjelaskan tanggung jawab pekerjaan, sedangkan peran, hak tindakan, dan cakupan menentukan kewenangan.

Pemeriksaan kewenangan wajib menjawab:
1. Siapa pengguna yang sedang masuk?
2. Apakah keanggotaannya masih aktif?
3. Apa posisi dan perannya?
4. Tindakan apa yang diperbolehkan?
5. Perusahaan mana yang boleh diakses?
6. Wilayah dan cabang mana yang boleh diakses?
7. Apakah tindakan memerlukan persetujuan pihak lain?

Posisi tidak otomatis memberikan seluruh kewenangan. Berlaku prinsip kewenangan minimum, penolakan secara bawaan jika izin tidak ditemukan, pemeriksaan pihak berbeda untuk transaksi tertentu, serta pencatatan aktivitas penting.

## 20. Integrasi Proses Bisnis

### 20.1 Penjualan hingga Pelaporan Keuangan
Pelanggan/Pesanan → Penetapan Harga → Kasir/Pembayaran → Dapur dan Pemenuhan → Persediaan Barang Jadi → Penyelesaian Pembayaran → Pencatatan Keuangan → Rekonsiliasi → Laporan Manajemen.

### 20.2 Pengadaan hingga Pembayaran Pemasok
Permintaan Pembelian → Persetujuan → Pesanan Pembelian → Penerimaan Barang → Pemeriksaan Kuantitas dan Kualitas → Kartu Persediaan → Tagihan Pemasok → Utang Usaha → Pembayaran Pemasok → Rekonsiliasi.

### 20.3 Produksi hingga Barang Jadi
Resep/BOM yang disetujui → Perencanaan Produksi → Pemakaian Bahan Baku → Barang Dalam Proses → Hasil Produksi Barang Jadi → Pencatatan Persediaan → Perhitungan Biaya dan Selisih Produksi.

### 20.4 Ketentuan Persediaan
Penjualan mengurangi persediaan **Barang Jadi**. Pemakaian **Bahan Baku** dicatat melalui proses produksi. Alur persediaan adalah Bahan Baku → Barang Dalam Proses → Barang Jadi. Resep dan komposisi yang bersifat rahasia hanya dapat dilihat oleh pihak yang berwenang.

### 20.5 Status Transaksi
Status pesanan, pembayaran, dan pemenuhan pesanan merupakan tiga status berbeda. Ketiganya harus mempunyai riwayat perubahan, alasan, waktu, pihak yang melakukan, serta hubungan yang dapat ditelusuri.

## 21. Standar Administrasi Bisnis Indonesia

Sistem mendukung rupiah, format tanggal dan waktu Indonesia, zona waktu cabang, ketentuan pajak, akuntansi, penggajian, dokumen transaksi, pembayaran, penyelesaian dana, pemasok, dan pelaporan. Aturan bisnis harus diterapkan pada perhitungan dan pencatatan, bukan hanya pada tampilan.

## 22. Standar Bahasa dan Istilah Produk

Bahasa antarmuka D’Lice menggunakan **Bahasa Indonesia bisnis yang profesional, ringkas, konsisten, dan mudah dipahami**. Gaya istilah mengacu pada kejelasan produk bisnis seperti Odoo dan Mekari, bukan bahasa pemrograman.

Pedoman:
- Gunakan nama proses bisnis yang dikenal pengguna.
- Utamakan kata kerja yang jelas untuk tombol dan tindakan.
- Gunakan istilah yang sama untuk proses yang sama di seluruh workspace.
- Hindari singkatan internal, istilah kode, nama tabel, dan istilah teknis pengembangan pada antarmuka pengguna.
- Istilah industri yang sudah lazim seperti POS, KDS, SKU, dan QRIS boleh dipakai bila membantu pemahaman; berikan penjelasan pada konteks pertama bila diperlukan.
- Pesan kesalahan menjelaskan masalah dan langkah yang dapat dilakukan pengguna.
- Status harus menjelaskan kondisi bisnis, bukan kondisi sistem pemrograman.
- Sediakan kamus istilah resmi dan kendali perubahan istilah.

### 22.1 Kamus Istilah Antarmuka Awal

| Istilah yang digunakan di D’Lice | Makna bagi pengguna |
|---|---|
| Pusat Kendali Eksekutif | Ringkasan kinerja perusahaan dan cabang |
| Penjualan | Transaksi penjualan pelanggan |
| Pesanan | Permintaan pembelian dari pelanggan |
| Pembayaran | Dana yang dibayarkan pelanggan |
| Penyelesaian Pembayaran | Pencocokan dana yang diterima dengan transaksi |
| Pemenuhan Pesanan | Proses menyiapkan dan menyerahkan pesanan |
| Dapur | Pengelolaan antrean dan pekerjaan dapur |
| Produksi | Pengolahan bahan menjadi produk |
| Resep dan Komposisi | Bahan, takaran, hasil, dan cara pembuatan |
| Bahan Baku | Bahan yang digunakan untuk produksi |
| Barang Dalam Proses | Produk yang sedang dikerjakan |
| Barang Jadi | Produk yang siap dijual atau diserahkan |
| Persediaan | Jumlah dan pergerakan barang |
| Gudang | Lokasi penyimpanan persediaan |
| Pemindahan Stok | Perpindahan barang antar lokasi/cabang |
| Permintaan Pembelian | Pengajuan kebutuhan barang |
| Pesanan Pembelian | Pemesanan barang kepada pemasok |
| Penerimaan Barang | Pencatatan barang yang diterima |
| Pemasok | Pihak penyedia barang atau jasa |
| Keuangan | Pengelolaan penerimaan, pengeluaran, dan saldo |
| Akuntansi | Pencatatan dan pelaporan keuangan |
| Karyawan | Data tenaga kerja |
| Posisi/Jabatan | Kedudukan pekerjaan dalam organisasi |
| Penugasan Cabang | Penempatan karyawan pada cabang |
| Hak Akses | Tindakan yang boleh dilakukan pengguna |
| Persetujuan | Keputusan resmi atas pengajuan |
| Riwayat Aktivitas | Catatan tindakan dan perubahan |
| Rekonsiliasi | Pencocokan catatan dengan bukti sumber |
| Laporan | Informasi untuk pemantauan dan keputusan |

Istilah di atas adalah kamus awal. Istilah legal, akuntansi, perpajakan, dan ketenagakerjaan harus ditinjau sesuai konteks Indonesia sebelum dijadikan istilah final.

### 22.2 Rujukan Mutu Bahasa dan Pengalaman Pengguna
Gunakan prinsip bahasa yang jelas dan berpusat pada pengguna serta prinsip interaksi manusia-sistem. Rujukan yang relevan meliputi ISO 24495-1 (plain language) dan ISO 9241-110 (dialogue principles). Pencantuman rujukan ini tidak berarti produk telah tersertifikasi atau dinyatakan memenuhi seluruh persyaratan ISO.

## 23. Standar Penerimaan dan Bukti

Kebutuhan lama, Feature ID, alur kerja, dan kriteria penerimaan tetap berlaku. Untuk fitur kritis, bukti harus mencakup kebutuhan, rancangan data, kewenangan, tampilan, pengujian, bukti penggunaan pada lingkungan uji, transaksi menyeluruh, serta rekonsiliasi.

E6 berarti transaksi menyeluruh dengan pengguna terautentikasi dan pencocokan hasil terhadap catatan operasional/keuangan terkait. Tampilan halaman, keberhasilan uji unit, atau status penggabungan pekerjaan saja tidak cukup untuk menyatakan fitur kritis selesai.

## 24. Aturan Pelestarian Kebutuhan dan Pengendalian Perubahan

- Seluruh 189 Feature ID pada daftar fitur resmi tetap dipertahankan.
- Tidak ada kebutuhan lama yang dihapus atau diganti hanya karena penyempurnaan arsitektur.
- Kategori **Existing** berarti kebutuhan lama tetap berlaku tanpa perubahan substansi.
- Kategori **Refined** berarti kebutuhan lama tetap berlaku, dengan penjelasan atau kriteria penerimaan yang diperjelas.
- Kategori **Added** berarti ketentuan baru yang melengkapi kebutuhan lama; tidak menggantikan Feature ID lama.
- Kategori **Superseded** hanya boleh digunakan bila ada keputusan eksplisit yang mengganti persyaratan lama, disertai alasan, rujukan keputusan, dan pemetaan ke persyaratan pengganti.
- Pada penyempurnaan tanggal 20 Desember 2026, tidak ada Feature ID lama yang dinyatakan Superseded.
- Status perubahan dalam matriks tidak mengubah status pelaksanaan fitur. Status audit seperti PARTIAL, NOT VERIFIED, BLOCKED, atau DONE tetap dicatat terpisah.

Matriks lengkap 189 Feature ID dan ketentuan tambahan disimpan pada `docs/FNB_OS_PRD_CHANGE_MATRIX_20261220.csv`.

## 25. Batas Perubahan dan Keamanan Rilis

Penyempurnaan dokumen tidak dengan sendirinya mengubah kode, basis data, hak akses, atau lingkungan operasional. Landing Page, Login Page, dan ERP tetap dipisahkan. Pratinjau workspace tetap menggunakan data sintetis. Autentikasi operasional mengikuti urutan implementasi yang telah disetujui. Pengujian isolasi perusahaan dan pengalihan pelanggan publik tetap menjadi prasyarat sebelum akses operasional dibuka.



## 26. Kanal Penjualan Reseller — Ketentuan yang Dipertahankan dan Dipertegas

**Akun Reseller tetap merupakan bagian resmi dari D’Lice FnB Operating System.** Reseller adalah mitra penjualan kembali yang menjalankan skema usaha berbeda dari pelanggan umum. Kanal ini tidak boleh dihapus, disamakan dengan pelanggan umum, atau diperlakukan sebagai pemasok. Reseller bukan pemasok.

### 26.1 Pemisahan hubungan bisnis
- **Pelanggan Umum:** membeli produk untuk konsumsi/penggunaan sendiri melalui kanal pemesanan umum.
- **Reseller:** membeli produk untuk dijual kembali berdasarkan ketentuan kemitraan, harga, jumlah minimum, jadwal pemesanan, pembayaran, dan persetujuan yang berlaku.
- **Pemasok:** menjual atau menyediakan barang/jasa kepada D’Lice melalui proses pengadaan.
- Satu pihak dapat mempunyai lebih dari satu hubungan bisnis hanya jika hubungan tersebut didaftarkan dan disetujui secara terpisah. Status sebagai reseller tidak otomatis memberikan akses karyawan, pemasok, atau pengelola perusahaan.

### 26.2 Sistem terintegrasi, kebijakan transaksi terpisah
Kanal Pelanggan Umum dan Reseller menggunakan data induk produk, katalog yang disetujui, ketersediaan, persediaan, pemenuhan, dan pencatatan keuangan D’Lice yang terintegrasi. Namun, setiap kanal mempunyai kebijakan komersial dan alur transaksi masing-masing.

Akun Reseller sekurang-kurangnya mempunyai:
- profil mitra dan status keanggotaan;
- katalog dan ketersediaan produk khusus reseller;
- kebijakan harga reseller yang dikelola Pemilik;
- ketentuan jumlah minimum dan jenjang kuantitas;
- jadwal pemesanan dan batas waktu pemesanan;
- pesanan penjualan reseller dan riwayat perubahan;
- bukti pembayaran dan proses pemeriksaan kantor pusat;
- status pemenuhan dan penyerahan pesanan;
- riwayat penyelesaian pembayaran serta pencatatan keuangan;
- laporan penjualan dan pembelian reseller sesuai hak akses.

### 26.3 Pemisahan transaksi dari pengadaan pemasok
Pesanan reseller merupakan **transaksi penjualan D’Lice kepada mitra reseller**, bukan Purchase Order untuk membeli barang dari pemasok. Data transaksi reseller dipisahkan dari dokumen pengadaan pemasok, termasuk daftar pesanan, rincian barang, snapshot harga, riwayat peristiwa, persetujuan, dan kunci pencegah transaksi ganda.

Nama proses antarmuka yang digunakan:
- **Akun Reseller**
- **Daftar Mitra Reseller**
- **Katalog Reseller**
- **Kebijakan Harga Reseller**
- **Pesanan Reseller**
- **Jadwal Pemesanan Reseller**
- **Bukti Pembayaran Reseller**
- **Persetujuan Pesanan Reseller**
- **Pemenuhan Pesanan Reseller**
- **Riwayat Transaksi Reseller**
- **Laporan Penjualan Reseller**

### 26.4 Ketentuan harga dan pembayaran
- Harga akhir ditetapkan oleh kebijakan server berdasarkan kanal, tenant, produk, jumlah, ruang lingkup kebijakan, masa berlaku, dan versi kebijakan.
- Harga yang disetujui disimpan sebagai snapshot pada setiap rincian transaksi agar perubahan harga berikutnya tidak mengubah transaksi terdahulu.
- Ketentuan harga Pelanggan Umum dan Reseller tidak boleh saling tertukar.
- Pembayaran reseller dapat menggunakan transfer bank atau QRIS sesuai kebijakan yang disetujui; bukti pembayaran diperiksa oleh pihak kantor pusat yang berwenang.
- Pesanan, pembayaran, dan pemenuhan pesanan mempunyai status serta riwayat masing-masing.
- Transaksi reseller harus direkonsiliasi dengan penerimaan pembayaran, penyelesaian dana, persediaan Barang Jadi, dan pencatatan keuangan.

### 26.5 Waktu pemesanan dan keputusan yang masih terbuka
Ketentuan minimum pemesanan H-2 dan batas waktu pukul 00.00 mengikuti zona waktu operasional yang ditetapkan. Perhitungan menggunakan waktu server dan kalender bisnis yang berlaku.

Dua hal berikut tetap memerlukan keputusan bisnis eksplisit sebelum aturan final diberlakukan:
1. Apakah pemesanan ditutup saat memasuki H-2 atau masih dapat dilakukan sepanjang H-2 sampai pukul 00.00 H-1.
2. Apakah tingkat harga reseller hanya berdasarkan jumlah pembelian atau juga berdasarkan tingkatan kemitraan reseller.

Dokumen ini tidak menetapkan salah satu pilihan tersebut secara sepihak.

### 26.6 Integrasi dengan 18 domain
Aktivitas reseller terhubung dengan Katalog Produk, Kebijakan Harga, Pengelolaan Pesanan, POS/Penjualan, Dapur dan Produksi, Persediaan, Pengiriman dan Pemenuhan, Keuangan dan Akuntansi, CRM/Pelanggan, Analitik, serta Pusat Kendali Eksekutif. Hak reseller hanya berlaku pada portal/fitur mitra yang ditetapkan; reseller tidak otomatis memperoleh akses ke workspace internal D’Lice.

## 27. Penerapan Bahasa Bisnis pada Seluruh Workspace

Kamus istilah resmi diterapkan pada seluruh 18 domain bisnis dan seluruh halaman pendukung di dalam ERP, termasuk navigasi, judul halaman, uraian, tombol tindakan, label dan petunjuk formulir, pilihan, status, notifikasi, tabel, laporan, dan pesan kesalahan.

Penerapan bahasa merupakan lapisan penyajian. Perubahan istilah yang terlihat pengguna tidak boleh mengubah nilai status yang tersimpan, kode transaksi, identitas data, hak akses, perhitungan harga, atau aturan bisnis. Setiap istilah harus konsisten pada seluruh workspace.

**Kanal Reseller wajib terlihat jelas sebagai kanal bisnis tersendiri**, dan tidak boleh diterjemahkan atau digabungkan ke menu Pengadaan/Pemasok. Nama menu yang disarankan adalah **Reseller** atau **Pengelolaan Reseller**, dengan subhalaman **Katalog Reseller**, **Pesanan Reseller**, **Kebijakan Harga Reseller**, dan **Pembayaran Reseller**.


### 26.7 Akun dan Ruang Kerja Mitra Reseller
- Akun Reseller tetap merupakan jenis akun mitra eksternal yang berbeda dari akun karyawan dan akun pemasok.
- Reseller menggunakan halaman Login yang sama sebagai pintu masuk platform, tetapi setelah identitas dan keanggotaannya diverifikasi, pengguna diarahkan hanya ke **Ruang Kerja Reseller**.
- Ruang Kerja Reseller merupakan ruang kerja mitra dengan cakupan terbatas pada profil kemitraan, katalog reseller, harga yang berlaku, pesanan, pembayaran, pemenuhan, dokumen, dan laporan milik reseller tersebut.
- Ruang Kerja Reseller bukan salah satu dari 17 posisi karyawan HR, tidak dihitung sebagai posisi jabatan, dan tidak memperoleh navigasi atau hak akses internal ERP.
- Ketentuan ini tidak menambah permukaan aplikasi utama keempat. Landing Page, Login Page, dan ERP tetap menjadi tiga batas utama produk; ruang kerja mitra merupakan jalur akses terbatas dalam platform yang sama.
- Pemisahan identitas, keanggotaan, tenant, dan cakupan data wajib mencegah reseller melihat data reseller lain maupun data internal D’Lice.
- Pengelolaan pesanan reseller oleh Owner/karyawan berwenang pada ERP internal tetap berbeda dari portal mandiri reseller. Keduanya terhubung ke catatan transaksi yang sama sesuai hak akses.

Catatan rancangan internal: transaksi reseller dicatat dalam kelompok entitas penjualan tersendiri (misalnya `reseller_sales_orders`, rincian pesanan, snapshot harga, riwayat peristiwa, persetujuan, dan pencegahan transaksi ganda). Entitas pengadaan pemasok tetap terpisah.

