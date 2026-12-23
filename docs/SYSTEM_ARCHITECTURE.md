# System Architecture – Retail POS

## 1. Prinsip Arsitektur
- **Offline-First**: SQLite adalah single source of truth lokal. Tidak ada ketergantungan jaringan atau server untuk fitur inti.
- **Feature-First Clean Architecture**: Setiap fitur di `lib/features/<feature_name>/` dipisahkan menjadi:
  - `presentation/`: UI (`ConsumerWidget` / `ConsumerStatefulWidget`), state controller (`Notifier` / `StateNotifier`), routing. Tidak boleh berisi SQL query atau aturan bisnis finansial.
  - `domain/`: Entity murni Dart, repository abstract interface, dan service/usecase yang menegakkan validasi bisnis & RBAC.
  - `data/`: Implementasi repository menggunakan Drift DAO/queries, mapper antara Drift row dan Domain entity.
  - `infrastructure/`: Integrasi OS/hardware/storage (secure storage, crypto, file system, printer driver, camera scanner).
- **Dependency Injection**: Menggunakan Riverpod `Provider` di seluruh aplikasi sehingga mudah di-override pada unit/widget test.

## 2. Struktur Direktori

```text
lib/
  core/
    constants/      # App constants, permission keys, role constants
    database/       # Drift AppDatabase, tables, migrations, seeders
    errors/         # AppFailure / AppException hierarchy
    router/         # GoRouter configuration & auth/role guards
    security/       # PasswordHasher (PBKDF2), PermissionGuard, SecureStorageService
    services/       # AuditLogService, DeviceIdService, SessionManager
    theme/          # Material 3 Light & Dark themes, spacing, breakpoints
    utils/          # Currency formatter (IDR), date helpers, UUID generator
  features/
    auth/           # Login (username/password & PIN), auto-lock, session
    dashboard/      # Ringkasan omzet, transaksi, stok menipis, aktivitas
    users/          # CRUD user, role & permission management
    ...             # Modul Phase 2-7 berikutnya
  shared/
    extensions/     # Context & formatting extensions
    models/         # Shared value objects (DateRangeFilter, Pagination, Result)
    widgets/        # ResponsiveScaffold, EmptyState, ErrorState, ConfirmDialog
```

## 3. Keamanan & Integritas Data
1. **Password & PIN Hashing**: Menggunakan PBKDF2-HMAC-SHA256 dengan salt acak 16-byte per user (`salt:hash`). Plaintext tidak pernah disimpan.
2. **Business-Logic RBAC**: Setiap aksi sensitif memeriksa `PermissionGuard.require(user, PermissionKey)` di lapisan domain/service, bukan hanya menyembunyikan tombol di UI.
3. **Database Integrity**:
   - `PRAGMA foreign_keys = ON;` selalu diaktifkan pada `beforeOpen`.
   - `PRAGMA journal_mode = WAL;` diaktifkan untuk performa baca/tulis bersamaan dan ketahanan crash.
   - Seluruh operasi stok & keuangan dibungkus `db.transaction(() async { ... })`.
   - Nominal Rupiah disimpan sebagai `INTEGER` (satuan Rupiah penuh, bebas error floating-point).
