# Testing & Quality Assurance – Retail POS

## Cakupan Pengujian
1. **Unit Tests (`test/unit/`)**:
   - Password & PIN hashing (PBKDF2-HMAC-SHA256 + salt verification).
   - RBAC `PermissionGuard` untuk role `OWNER`, `ADMIN`, `CASHIER`.
   - Perhitungan kasir: subtotal, diskon item & transaksi, pajak, total, kembalian.
   - Kalkulasi stok, moving weighted average HPP, keuntungan kotor, retur, dan rumus saldo shift.
   - Validasi database in-memory Drift (foreign key, migration, atomic transaction rollback).

2. **Widget Tests (`test/widget/`)**:
   - Render halaman Login (Username/Password & PIN), validasi form, error state.
   - Render Dashboard & navigasi responsif (Smartphone BottomNavigation vs Tablet NavigationRail).

3. **Integration Tests (`integration_test/`)**:
   - End-to-end flow offline: Login -> Master Produk -> Shift -> Transaksi POS -> Stok berkurang -> Retur -> Backup & Restore.

4. **Hardware & Edge-Case Checklist**:
   - Printer Bluetooth, USB OTG, LAN (58mm & 80mm), disconnect, timeout, reprint.
   - Uji tanpa internet, force close, double submission, barcode tidak dikenal, file backup korup.

## Menjalankan Test di GitHub Actions
Setiap push atau Pull Request otomatis menjalankan `flutter analyze` dan `flutter test` pada Ubuntu runner melalui `.github/workflows/flutter-ci.yml`.
