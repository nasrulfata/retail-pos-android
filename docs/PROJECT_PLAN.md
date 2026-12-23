# Project Plan – Retail POS Android (Offline-First)

## Visi Produk
Membangun aplikasi kasir Android profesional yang 100% offline-first untuk toko retail, minimarket, toko kelontong, toko sembako, toko pakaian, dan UMKM, dengan build & QA sepenuhnya berjalan di GitHub Actions tanpa mewajibkan SDK lokal.

## Tahapan Implementasi

| Phase | Nama | Ruang Lingkup | Status |
| :--- | :--- | :--- | :--- |
| **Phase 1** | **Foundation** | Setup repo, GitHub Actions CI/CD, Arsitektur, Drift SQLite DB & Migration, Auth (Password & PIN), RBAC, Responsive Shell, Dashboard dasar | 🔄 In Progress |
| **Phase 2** | **Master Data** | CRUD Produk, Kategori, Satuan, Multi-Barcode, Varian, Pelanggan, Supplier, Import/Export Excel/CSV | ⏳ Pending |
| **Phase 3** | **POS & Shift** | Halaman Kasir (Smartphone & Tablet), Keranjang, Diskon, Pajak, Hold/Resume, Split Payment, Atomic Transaction, Shift Kasir (Open/Active/Close) | ⏳ Pending |
| **Phase 4** | **Printer Thermal** | Abstraksi Printer, Bluetooth, USB OTG, LAN TCP/IP, ESC/POS 58mm & 80mm, Print Job Queue, Test Print, Reprint | ⏳ Pending |
| **Phase 5** | **Inventory & Retur** | Pembelian, Mutasi Stok, Moving Weighted Average HPP, Stock Opname, Retur Penjualan/Pembelian, Void Reversal | ⏳ Pending |
| **Phase 6** | **Report & Analytics** | Laporan Penjualan, Laba Kotor, Produk Terlaris/Tidak Laku, Shift, Performa Kasir, Export PDF & Excel | ⏳ Pending |
| **Phase 7** | **System & Backup** | Backup & Restore (SAF, Checksum SHA-256, Pre-restore backup), Audit Log Viewer, Store Settings, Security Review | ⏳ Pending |
| **Phase 8** | **Release v1.0.0** | Full Integration Testing, Performance Profiling, Signed Release APK & AAB via GitHub Actions, GitHub Release | ⏳ Pending |
