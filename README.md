# Retail POS – Android Offline-First

Aplikasi kasir (Point of Sale) Android profesional berbasis **Flutter** dan **SQLite (Drift)** yang dirancang **100% offline-first**, cepat, akurat, mendukung multi-user, printer thermal ESC/POS (Bluetooth, USB, LAN), manajemen shift kasir, inventory, laporan, serta backup/restore lokal.

Seluruh proses **testing dan build APK/AAB berjalan di GitHub Actions** — **tidak memerlukan instalasi Flutter SDK, Dart SDK, maupun Android SDK di komputer lokal.**

---

## Fitur Utama

- **100% Offline-First**: Seluruh fitur inti (kasir, stok, shift, laporan, cetak struk, backup) berjalan tanpa koneksi internet.
- **Multi-User & RBAC**: Role `OWNER`, `ADMIN`, dan `CASHIER` dengan login Username/Password maupun PIN (di-hash dengan PBKDF2-HMAC-SHA256 + salt acak) dan validasi hak akses di lapisan business logic.
- **Responsif Smartphone & Tablet**: Bottom navigation ringkas di smartphone; split-view produk + keranjang di tablet. Light & Dark mode.
- **Kasir (POS) Cepat**: Scan barcode kamera/manual, keranjang, diskon item/transaksi, pajak, hold/resume transaksi, split payment, dan atomic transaction.
- **Printer Thermal ESC/POS**: Abstraksi printer untuk Bluetooth, USB OTG, dan LAN (58mm & 80mm) dengan print job queue & retry.
- **Inventory & Pembelian**: Supplier, pembelian, mutasi stok, stock opname, moving weighted average HPP, retur & void reversal.
- **Shift Kasir**: Open shift, kas masuk/keluar, close shift dengan perhitungan saldo diharapkan vs uang aktual.
- **Backup & Restore Lokal**: Export/import backup dengan metadata, schema version, checksum SHA-256, dan pre-restore safety backup.
- **Cloud-Sync Ready**: Setiap tabel memiliki `uuid`, `created_at`, `updated_at`, `deleted_at`, `sync_status`, `device_id`, serta tabel `sync_outbox`.

---

## Technology Stack

| Lapisan | Teknologi |
| :--- | :--- |
| Framework | Flutter (stable) & Dart |
| Database | SQLite + Drift ORM (WAL mode, FK enforced) |
| State Management | Riverpod (`flutter_riverpod`) |
| Routing | GoRouter (`go_router`) |
| Security | `flutter_secure_storage` (`^9.2.2`) + `crypto` (`^3.0.6`, PBKDF2-HMAC-SHA256) |
| Preferences | `shared_preferences` (`^2.3.3`) |
| Barcode & Media | `mobile_scanner` (`^6.0.2`), `image_picker` (`^1.1.2`), `file_picker` (`^10.1.2`) |
| Import / Export | `csv` (`^6.0.0`), `excel` (`^4.0.6`), `pdf` (`^3.11.1`), `archive` (`^3.6.1`), `share_plus` (`^10.1.4`) |
| CI/CD & Build | GitHub Actions (Ubuntu runner, Flutter, JDK 17, Android SDK) |

---

## Arsitektur

Menggunakan **Feature-First Clean Architecture** dengan pemisahan:
- `presentation/` (Pages, Widgets, Riverpod Providers/Controllers)
- `domain/` (Entities, Repository Interfaces, UseCases / Services)
- `data/` (Repository Implementations, Drift Data Sources, Mappers)
- `infrastructure/` (Hardware, File System, Crypto, Printer Drivers)

Detail lengkap lihat [docs/SYSTEM_ARCHITECTURE.md](docs/SYSTEM_ARCHITECTURE.md) dan [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md).

---

## Cara Development & Build Tanpa Local SDK (GitHub Cloud Build)

1. **Edit Kode**: Gunakan GitHub Web Editor (tekan `.` di repo GitHub), GitHub Codespaces, atau AI Coding Agent.
2. **Branching**:
   - `main`: Production-ready code.
   - `development`: Integrasi fitur aktif.
   - `feature/*`: Pengembangan fitur per modul.
3. **Otomatisasi CI/CD**:
   - Setiap **Pull Request** atau **Push** ke `main` / `development` otomatis menjalankan `flutter-ci.yml` (`dart format`, `flutter analyze`, `flutter test`).
   - Workflow `android-build.yml` otomatis membangun `retail-pos-v1.0.0.apk` (debug & unsigned release jika signing belum diset) dan `.aab`.
4. **Download APK / AAB**:
   - Buka tab **Actions** di GitHub repository Anda.
   - Pilih run terbaru dari **Android Build** atau **Flutter CI**.
   - Scroll ke bagian **Artifacts** dan unduh `retail-pos-debug-apk` atau `retail-pos-release-apk`.
5. **Membuat Release (Tag)**:
   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```
   Workflow `android-release.yml` akan otomatis membuat **GitHub Release** dan melampirkan file APK & AAB.

Panduan lengkap GitHub Actions, Signing Secrets, Printer, dan Backup tersedia di:
- [docs/GITHUB_BUILD.md](docs/GITHUB_BUILD.md)
- [docs/PRINTER_INTEGRATION.md](docs/PRINTER_INTEGRATION.md)
- [docs/BACKUP_RESTORE.md](docs/BACKUP_RESTORE.md)
