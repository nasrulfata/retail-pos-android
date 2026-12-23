# Backup & Restore – Retail POS

## Prinsip Keamanan Data
- Seluruh backup dilakukan secara lokal menggunakan **Storage Access Framework (SAF)** atau folder penyimpanan yang dipilih pengguna di Android.
- **Tidak ada klaim backup cloud otomatis** pada v1.0.0.
- Sebelum melakukan backup, SQLite WAL di-checkpoint (`PRAGMA wal_checkpoint(TRUNCATE)`) agar file database konsisten dan tidak setengah jadi.

## Format Paket Backup
Setiap backup menghasilkan arsip tervalidasi yang berisi:
- File database SQLite (`retail_pos.db`).
- `metadata.json`: `app_version`, `schema_version`, `created_at`, `device_id`, `sha256_checksum`.

## Proses Restore Aman
1. Pilih file backup.
2. Validasi struktur arsip, `schema_version`, dan cocokkan **SHA-256 checksum**.
3. Jika tidak valid atau korup, tolak restore dan tampilkan pesan error yang jelas.
4. Jika valid, buat **pre-restore safety backup** dari database aktif saat ini.
5. Tutup koneksi Drift aktif, ganti file database, dan buka ulang koneksi serta jalankan migrasi bila diperlukan.
