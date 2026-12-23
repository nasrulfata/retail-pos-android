# Cloud Sync Roadmap – Retail POS

Versi 1.0.0 adalah **100% offline-first** tanpa ketergantungan backend. Namun skema database dan repository telah disiapkan untuk sinkronisasi cloud di masa depan.

## Kesiapan Skema Database
- Setiap entitas bisnis memiliki `id` (UUID v4), `created_at`, `updated_at`, `deleted_at` (soft delete), `sync_status`, `device_id`, dan `source_device_id`.
- Tabel `sync_outbox` mencatat mutasi lokal (`insert`, `update`, `delete`) sebagai antrean sinkronisasi.

## Strategi Sinkronisasi Masa Depan
1. **Idempotency**: Setiap request sync membawa UUID transaksi/entitas dan `idempotency_key` untuk mencegah duplikasi saat retry jaringan.
2. **Conflict Resolution**:
   - Transaksi penjualan & mutasi stok bersifat **append-only** (tidak pernah overwrite transaksi perangkat lain; nomor invoice di-prefix `device_id` atau disinkronkan via server sequence).
   - Master data (produk, harga) menggunakan **Last-Write-Wins (LWW)** berbasis `updated_at` atau resolusi manual untuk konflik kritis, **tanpa menimpa data lokal secara diam-diam**.
3. **Data Ownership**: Repository lokal (`Local*Repository`) terpisah dari implementasi remote (`Remote*Repository`) sehingga modul sinkronisasi dapat ditambahkan sebagai layer terpisah di versi berikutnya.
