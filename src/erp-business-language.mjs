/**
 * D’Lice business-language layer.
 * Presentation-only Indonesian terminology; never changes API values, identifiers,
 * stored statuses, permission keys, or transaction data.
 */
const PHRASES = [
  ["D’Lice OPERASIONAL · POS · MULTI-BRANCH ERP", "D’Lice · SISTEM OPERASIONAL, KASIR & MULTI-CABANG"],
  ["Owner & operational cockpit", "Pusat Kendali Pemilik & Operasional"],
  ["Executive Command Center", "Pusat Kendali Eksekutif"],
  ["Executive command center", "Pusat Kendali Eksekutif"],
  ["SaaS Tenant Management", "Pengelolaan Platform & Perusahaan"],
  ["Procurement & supplier", "Pengadaan & Pemasok"],
  ["Procurement governance", "Pengendalian Pengadaan"],
  ["Inventory & warehouse", "Persediaan & Gudang"],
  ["Kitchen & production", "Dapur & Produksi"],
  ["Delivery & fulfilment", "Pengiriman & Pemenuhan Pesanan"],
  ["Delivery & Fulfillment", "Pengiriman & Pemenuhan Pesanan"],
  ["Franchise & expansion", "Kemitraan & Pengembangan Cabang"],
  ["Franchise & Expansion", "Kemitraan & Pengembangan Cabang"],
  ["BI & analytics", "Analisis & Laporan Bisnis"],
  ["BI & reporting", "Analisis & Pelaporan Bisnis"],
  ["CRM & Loyalty", "Pelanggan & Loyalitas"],
  ["HR & Workforce", "SDM & Ketenagakerjaan"],
  ["Finance & accounting", "Keuangan & Akuntansi"],
  ["POS & checkout", "Kasir & Pembayaran"],
  ["Order & fulfillment", "Pesanan & Pemenuhan"],
  ["Order management", "Pengelolaan Pesanan"],
  ["Branch operations", "Operasional Cabang"],
  ["Owner workspace", "Ruang Kerja Pemilik"],
  ["Platform workspace", "Ruang Kerja Pengelola Platform"],
  ["Reseller operations", "Pengelolaan Reseller"],
  ["Reseller order desk", "Pengelolaan Pesanan Reseller"],
  ["Reseller order", "Pesanan Reseller"],
  ["Settlement review", "Pemeriksaan Penyelesaian Pembayaran"],
  ["Fulfilment calendar", "Jadwal Pemenuhan Pesanan"],
  ["Price policy", "Kebijakan Harga"],
  ["Price snapshot", "Harga pada Saat Transaksi"],
  ["Approval queue", "Daftar Menunggu Persetujuan"],
  ["Purchase orders", "Pesanan Pembelian"],
  ["Purchase order", "Pesanan Pembelian"],
  ["Purchase requisition", "Permintaan Pembelian"],
  ["Requisition pipeline", "Daftar Permintaan Pembelian"],
  ["Receiving desk", "Penerimaan Barang"],
  ["Stock by bucket", "Saldo Persediaan berdasarkan Kelompok"],
  ["Movement ledger", "Kartu Pergerakan Persediaan"],
  ["Replenishment", "Pengisian Kembali Persediaan"],
  ["Opening checklist", "Daftar Periksa Pembukaan"],
  ["Shift handover", "Serah Terima Shift"],
  ["Branch directory", "Direktori Cabang"],
  ["Position map", "Pemetaan Jabatan"],
  ["Assignment scope", "Cakupan Penugasan"],
  ["People directory", "Data Karyawan"],
  ["People operations", "Pengelolaan SDM"],
  ["Workforce planning", "Perencanaan Tenaga Kerja"],
  ["Audience segments", "Kelompok Pelanggan"],
  ["Campaign calendar", "Jadwal Kampanye"],
  ["Loyalty journey", "Program Loyalitas Pelanggan"],
  ["Dispatch board", "Daftar Pengiriman"],
  ["Courier tracking", "Pelacakan Kurir"],
  ["Failed delivery", "Pengiriman Bermasalah"],
  ["Lead pipeline", "Daftar Calon Mitra"],
  ["Due diligence", "Uji Kelayakan"],
  ["Opening readiness", "Kesiapan Pembukaan Cabang"],
  ["Forecast studio", "Perencanaan dan Proyeksi"],
  ["Data evidence", "Bukti dan Kualitas Data"],
  ["Approval inbox", "Daftar Persetujuan"],
  ["Delegation & limits", "Pendelegasian dan Batas Kewenangan"],
  ["Audit trail", "Riwayat Aktivitas"],
  ["Company overview", "Ikhtisar Perusahaan"],
  ["Enterprise pulse", "Ringkasan Kinerja Perusahaan"],
  ["Governance gates", "Pengendalian dan Kepatuhan"],
  ["Decision queue", "Daftar Keputusan"],
  ["Network pulse", "Ringkasan Jaringan Cabang"],
  ["Service control", "Pengendalian Layanan"],
  ["Branch readiness", "Kesiapan Cabang"],
  ["Order lifecycle", "Tahapan Pesanan"],
  ["Exception queue", "Daftar Pengecualian"],
  ["Channel mix", "Komposisi Kanal Penjualan"],
  ["KDS stations", "Stasiun Dapur"],
  ["Batch planning", "Perencanaan Produksi"],
  ["Quality & waste", "Mutu dan Susut Produksi"],
  ["Register preview", "Pratinjau Kasir"],
  ["Shift summary", "Ringkasan Shift"],
  ["Tender & receipt", "Pembayaran dan Struk"],
  ["Settlement monitor", "Pemantauan Penyelesaian Pembayaran"],
  ["Journal control", "Pengendalian Jurnal"],
  ["Cash & close", "Kas dan Tutup Kas"],
  ["Performance overview", "Ringkasan Kinerja"],
  ["Exception analysis", "Analisis Pengecualian"],
  ["Data quality", "Kualitas Data"],
  ["Product catalogue", "Katalog Produk"],
  ["Availability matrix", "Matriks Ketersediaan Produk"],
  ["Product governance", "Pengendalian Produk"],
  ["Tenant directory", "Daftar Perusahaan"],
  ["Subscription & billing", "Langganan dan Penagihan"],
  ["Usage & controls", "Pemakaian dan Pengendalian"],
  ["Approval PO", "Persetujuan Pesanan Pembelian"],
  ["Ringkasan usaha", "Ringkasan Operasional"],
  ["LIHAT WORKSPACE", "LIHAT RUANG KERJA"],
  ["WORKSPACE", "RUANG KERJA"],
  ["Cabang aktif", "Cabang yang Dipilih"],
  ["Muat ulang data", "Perbarui Data"],
  ["Perbarui cabang", "Perbarui Daftar Cabang"],
  ["Memuat jabatan…", "Memuat daftar jabatan…"],
  ["Memuat cabang…", "Memuat daftar cabang…"],
  ["Tidak ada transaksi yang memenuhi business-date cutoff.", "Tidak ada transaksi pada tanggal operasional yang dipilih."],
  ["Tidak ada order online yang menunggu fulfillment.", "Tidak ada pesanan daring yang menunggu pemenuhan."],
  ["Belum ada konfigurasi provider.", "Belum ada pengaturan penyedia layanan."],
  ["Belum ada rekonsiliasi.", "Belum ada pencocokan data."],
  ["Tidak ada data", "Data tidak tersedia"],
  ["Read only", "Hanya dapat dilihat"],
  ["Preview", "Pratinjau"],
  ["Preview only", "Khusus pratinjau"],
  ["Simulasi", "Data contoh"],
  ["Fixture", "Data contoh"],
  ["Draft", "Konsep"],
  ["Pending approval", "Menunggu persetujuan"],
  ["Pending", "Menunggu"],
  ["Submitted", "Diajukan"],
  ["Processing", "Sedang diproses"],
  ["Partially paid", "Dibayar sebagian"],
  ["Refunded", "Dana dikembalikan"],
  ["Issued", "Diterbitkan"],
  ["Received", "Diterima"],
  ["Ready", "Siap"],
  ["Expired", "Kedaluwarsa"],
  ["Suspended", "Ditangguhkan"],
  ["Trial", "Uji Coba"],
  ["Success", "Berhasil"],
  ["Approved", "Disetujui"],
  ["Rejected", "Ditolak"],
  ["Cancelled", "Dibatalkan"],
  ["Canceled", "Dibatalkan"],
  ["Paid", "Lunas"],
  ["Unpaid", "Belum dibayar"],
  ["Preparing", "Sedang disiapkan"],
  ["Queued", "Dalam antrean"],
  ["In progress", "Sedang berlangsung"],
  ["In review", "Sedang ditinjau"],
  ["Needs review", "Perlu ditinjau"],
  ["Complete", "Selesai"],
  ["Completed", "Selesai"],
  ["Failed", "Gagal"],
  ["Delivered", "Telah diserahkan"],
  ["Picked up", "Telah diambil kurir"],
  ["In transit", "Dalam perjalanan"],
  ["Active", "Aktif"],
  ["Inactive", "Tidak aktif"],
  ["Published", "Dipublikasikan"],
  ["Unassigned", "Belum ditugaskan"],
  ["Overdue", "Terlambat"],
  ["Matched", "Sesuai"],
  ["Unmatched", "Belum cocok"],
  ["Healthy", "Baik"],
  ["Blocked", "Terhambat"],
  ["Today", "Hari ini"],
  ["Future", "Akan datang"],
  ["Daily", "Harian"],
  ["Central", "Pusat"],
  ["Tenant", "Perusahaan"],
  ["Branch", "Cabang"],
  ["Region", "Wilayah"],
  ["Company", "Perusahaan"],
  ["Supplier", "Pemasok"],
  ["Buyer", "Pelanggan"],
  ["Requester", "Pemohon"],
  ["Approver", "Pemberi Persetujuan"],
  ["Approval", "Persetujuan"],
  ["Approvals", "Persetujuan"],
  ["Settlement", "Penyelesaian Pembayaran"],
  ["Fulfillment", "Pemenuhan Pesanan"],
  ["Fulfilment", "Pemenuhan Pesanan"],
  ["Order", "Pesanan"],
  ["Orders", "Pesanan"],
  ["Inventory", "Persediaan"],
  ["Warehouse", "Gudang"],
  ["Purchasing", "Pengadaan"],
  ["Production", "Produksi"],
  ["Kitchen", "Dapur"],
  ["Finance", "Keuangan"],
  ["Accounting", "Akuntansi"],
  ["Reports", "Laporan"],
  ["Reporting", "Pelaporan"],
  ["Analytics", "Analisis"],
  ["Dashboard", "Ringkasan"],
  ["Overview", "Ikhtisar"],
  ["Catalogue", "Katalog"],
  ["Catalog", "Katalog"],
  ["Products", "Produk"],
  ["Product", "Produk"],
  ["Availability", "Ketersediaan"],
  ["Reconciliation", "Rekonsiliasi"],
  ["Reconcile", "Rekonsiliasi"],
  ["Cashier", "Kasir"],
  ["Cash", "Kas"],
  ["Receipt", "Struk"],
  ["Payment", "Pembayaran"],
  ["Payments", "Pembayaran"],
  ["Refund", "Pengembalian Dana"],
  ["Discount", "Diskon"],
  ["Revenue", "Pendapatan"],
  ["Gross", "Kotor"],
  ["Net", "Bersih"],
  ["Transactions", "Transaksi"],
  ["Transaction", "Transaksi"],
  ["Staff", "Karyawan"],
  ["Employee", "Karyawan"],
  ["Employees", "Karyawan"],
  ["Position", "Jabatan"],
  ["Job positions", "Jabatan"],
  ["Assignment", "Penugasan"],
  ["Assignments", "Penugasan"],
  ["Branch Manager", "Manajer Cabang"],
  ["Shift Leader", "Ketua Shift"],
  ["Owner", "Pemilik"],
  ["Delivery", "Pengiriman"],
  ["Courier", "Kurir"],
  ["Franchise", "Kemitraan"],
  ["Expansion", "Pengembangan"],
  ["Campaign", "Kampanye"],
  ["Loyalty", "Loyalitas"],
  ["Customer", "Pelanggan"],
  ["Customers", "Pelanggan"],
  ["People", "SDM"],
  ["Workforce", "Tenaga Kerja"],
  ["Training", "Pelatihan"],
  ["Schedule", "Jadwal"],
  ["Schedules", "Jadwal"],
  ["Attendance", "Kehadiran"],
  ["Payroll", "Penggajian"],
  ["Invoice", "Faktur"],
  ["Invoices", "Faktur"],
  ["Subscription", "Langganan"],
  ["Subscriptions", "Langganan"],
  ["Billing", "Penagihan"],
  ["Usage", "Pemakaian"],
  ["Alerts", "Peringatan"],
  ["Alert", "Peringatan"],
  ["Open", "Terbuka"],
  ["Closed", "Ditutup"],
  ["Status", "Status"],
  ["Scope", "Cakupan"],
  ["Pending", "Menunggu"],
  ["Refresh", "Perbarui"],
  ["Submit", "Ajukan"],
  ["Publish", "Publikasikan"],
  ["Review", "Tinjau"],
  ["Approve", "Setujui"],
  ["Reject", "Tolak"],
  ["Cancel", "Batalkan"],
  ["Reopen", "Buka Kembali"],
  ["Save", "Simpan"],
  ["Create", "Buat"],
  ["Edit", "Ubah"],
  ["Delete", "Hapus"],
  ["Search", "Cari"],
  ["Filter", "Saring"],
  ["Export", "Ekspor"],
  ["Download", "Unduh"],
  ["Upload", "Unggah"],
  ["Select", "Pilih"],
  ["Choose", "Pilih"],
  ["Details", "Rincian"],
  ["History", "Riwayat"],
  ["Evidence", "Bukti"],
  ["Control", "Pengendalian"],
  ["Controls", "Pengendalian"],
  ["Target", "Sasaran"],
  ["Actual", "Realisasi"],
  ["Variance", "Selisih"],
  ["Branch readiness", "Kesiapan Cabang"],
  ["On-time", "Tepat Waktu"],
  ["Active preview", "Aktif (Pratinjau)"],
  ["Trial preview", "Uji Coba (Pratinjau)"],
  ["Not provisioned", "Belum disiapkan"],
  ["Gate closed", "Akses masih ditutup"],
  ["Nonaktif", "Tidak aktif"]
];

const SORTED = [...PHRASES].sort((a,b)=>b[0].length-a[0].length);
const escapeRegExp = value => value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const PATTERNS = SORTED.map(([source,target])=>[
  new RegExp(`(^|[^\\p{L}\\p{N}_])(${escapeRegExp(source)})(?=$|[^\\p{L}\\p{N}_])`, "giu"),
  target
]);

export function translateDliceBusinessText(value) {
  let text = String(value ?? "");
  for (const [pattern,target] of PATTERNS) text = text.replace(pattern, (_match,prefix)=>prefix+target);
  return text;
}

function translateNode(node) {
  if (node.nodeType !== 3 || !node.nodeValue?.trim()) return;
  const parent = node.parentElement;
  if (!parent || /^(SCRIPT|STYLE|CODE|PRE|TEXTAREA|NOSCRIPT)$/.test(parent.tagName)) return;
  const translated = translateDliceBusinessText(node.nodeValue);
  if (translated !== node.nodeValue) node.nodeValue = translated;
}

function translateElement(element) {
  if (!(element instanceof Element)) return;
  for (const attr of ["placeholder","title","aria-label"]) {
    const value = element.getAttribute(attr);
    if (value) {
      const translated = translateDliceBusinessText(value);
      if (translated !== value) element.setAttribute(attr, translated);
    }
  }
  if (/^(BUTTON|OPTION)$/.test(element.tagName) && element.hasAttribute("value")) {
    const value = element.getAttribute("value");
    const translated = translateDliceBusinessText(value);
    if (translated !== value) element.setAttribute("value", translated);
  }
  if (element.tagName === "INPUT" && /^(button|submit)$/.test(element.type)) {
    const translated = translateDliceBusinessText(element.value);
    if (translated !== element.value) element.value = translated;
  }
}

export function applyDliceBusinessLanguage(root = document) {
  if (!root?.createTreeWalker) return () => {};
  const walker = root.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  let node;
  while ((node = walker.nextNode())) translateNode(node);
  root.querySelectorAll?.("*").forEach(translateElement);
  const observer = new MutationObserver(records => {
    for (const record of records) {
      if (record.type === "characterData") translateNode(record.target);
      for (const added of record.addedNodes || []) {
        if (added.nodeType === 3) translateNode(added);
        else if (added.nodeType === 1) {
          translateElement(added);
          const childWalker = document.createTreeWalker(added, NodeFilter.SHOW_TEXT);
          let child;
          while ((child = childWalker.nextNode())) translateNode(child);
          added.querySelectorAll?.("*").forEach(translateElement);
        }
      }
      if (record.type === "attributes") translateElement(record.target);
    }
  });
  observer.observe(root, {subtree:true,childList:true,characterData:true,attributes:true,attributeFilter:["placeholder","title","aria-label","value"]});
  return () => observer.disconnect();
}
