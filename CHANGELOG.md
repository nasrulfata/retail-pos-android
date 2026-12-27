# Changelog

All notable changes to **Retail POS** will be documented in this file.

## [1.2.0] - Main Menu, Storage Export Fix & Payment Settings (2026-12-27)

### Added & Fixed
- **Main Menu (`main_menu`)**: Added KasGo-inspired `/menu` landing page after login with live clock/date, store & user profile card, clickable system notifications (unopened shift, missing backup, low stock, held sales), cash shift status card, today's SQLite business summary, and responsive permission-filtered "Menu Utama" grid (3-column phone / 2-column tablet split).
- **Report Export to Android Storage (`reports`, native `FileExportHandler`)**: Fixed report export so `.xlsx`, `.pdf`, and `.csv` files save directly to `Download/RetailPOS/` via Android `MediaStore` (`MethodChannel('com.retailpos/file_export')`) or user-selected SAF folder (`FilePicker.platform.getDirectoryPath()`), with file existence/size verification, recognizable filenames (`Laporan_<Jenis>_<Tanggal>.<ext>`), plus Share & Re-export actions.
- **Payment Settings (`settings/payments`)**: Added schema v3 (`payment_methods`, `payment_bank_accounts`, `payment_qris_configs`), `PaymentSettingsPage` (toggle active methods, multi-bank CRUD, multi-QRIS CRUD with image upload & preview, and toggle for printing payment info on thermal receipts), POS `PaymentDialog` integration (active methods, bank selector + copy account number, QRIS image display), and optional thermal receipt payment info.
- Added unit and widget tests (`payment_settings_and_export_test.dart`, `main_menu_widget_test.dart`).

## [1.1.0] - Invoice & Sales Receipt Enhancement (2026-12-27)

### Added
- **Invoice Penjualan (`invoices`)**: Schema migration v2 (`invoice_generated_at`, `invoice_status`, `store_snapshot_json`, `payment_info_snapshot_json`, `customer_snapshot_json`, `cashier_name_snapshot` on `sales`).
- **Sequential Unique Invoice Number**: `INV/YYYY/MM/000001` generated inside the checkout database transaction.
- **Immutable Snapshots**: Historical invoices preserve store identity (including logo & email), customer info (`Pelanggan Umum` fallback), itemized prices/discounts, split payments, and bank transfer / QRIS details (including QRIS image) even if store or product settings change later.
- **In-App Preview, PDF Export & Sharing**: `InvoicePreviewPage`, `InvoiceHistoryPage` (search by invoice number, customer, cashier, date range, status), `InvoicePdfService` (save to Downloads / SAF folder & share via `share_plus`), and thermal receipt reprint (`58mm` / `80mm`).
- **Enhanced Store & Payment Settings**: Added store logo, email, bank name/holder/number, QRIS note & QRIS image picker in `StoreSettingsPage`.
- Added unit and widget tests (`invoice_test.dart`, `invoice_page_widget_test.dart`).

## [1.0.0] - Production Release (2026-12-23)

### Added
- **End-to-End Integration Test (`integration_test/app_flow_test.dart`)**: Verifies the full offline business flow from Owner Setup, Master Data, Purchase (Moving Weighted Average HPP), Shift Open, POS Split-Payment Checkout, Sales Return, Shift Close, Comprehensive Reports + PDF/Excel Export, to Backup & Safe Restore.
- **Documentation & Release Readiness**: Finalized `PROJECT_PLAN.md`, `CHANGELOG.md`, and `v1.0.0` release tag configuration for automated GitHub Releases (`android-release.yml`).

## [0.7.0] - Phase 7: Backup, Restore, Audit Log & Store Settings (2026-12-23)

### Added
- **Local Backup & Restore (`backup`)**: `BackupService` performing `PRAGMA wal_checkpoint(TRUNCATE)`, packaging `retail_pos.db` + `metadata.json` (`schema_version`, `sha256_checksum`, `device_id`) into `.rposbackup` archives, validating integrity before restore, and creating automatic pre-restore safety backups.
- **Store, Payment & Security Settings (`settings`)**: `StoreSettingsPage` for store profile, receipt header/footer, default tax %, bank/QRIS manual info, auto-lock timeout, auto-backup toggle, and Owner-only negative stock policy.
- **Audit Log Viewer**: `AuditLogsPage` with action filter and user attribution (`audit_logs.view` RBAC).
- Added unit and widget tests for Phase 7 (`backup_and_settings_test.dart`, `settings_and_backup_widget_test.dart`).

## [0.6.0] - Phase 6: Reports & PDF/Excel Export (2026-12-23)

### Added
- **Comprehensive Reports (`reports`)**: Daily/weekly/monthly/custom period filters, category filter, net sales & gross profit (accounting for returns and voided sales), payment method breakdown, cashier performance, top-selling & unsold products, purchases, cash-in/cash-out, and daily sales bar chart.
- **PDF & Excel Export**: `ReportExportService` generating A4 multi-page PDF (`pdf` package) and multi-sheet `.xlsx` workbooks (`excel` package) saved locally offline.
- Added unit and widget tests for Phase 6 (`reports_test.dart`, `reports_page_widget_test.dart`).

## [0.5.0] - Phase 5: Inventory, Purchases, Stock Opname & Returns/Void (2026-12-23)

### Added
- **Purchases (`purchases`)**: Supplier purchase recording in a single DB transaction with automatic stock-in, `stock_movements` logging, and **Moving Weighted Average HPP** cost price calculation.
- **Inventory (`inventory`)**: Stock movements history, manual stock adjustments (in/out with mandatory reason and negative-stock guard), and Stock Opname (system vs physical count reconciliation).
- **Sales Returns & Void (`returns`)**: Invoice-based item return with over-return prevention, good (restocked) vs damaged (non-restocked) condition handling, cash refund tracking in shift summary, and RBAC-protected Void reversal.
- **MLKit Barcode ProGuard Rules**: Added `android/app/proguard-rules.pro` and preserved it in CI builds to prevent R8 obfuscation NPEs in `mobile_scanner`.
- Added unit and widget tests for Phase 5 (`inventory_and_returns_test.dart`, `inventory_page_widget_test.dart`).

## [0.4.0] - Phase 4: Thermal Printer ESC/POS (2026-12-23)

### Added
- **Thermal Printer Abstraction (`printer`)**: Transport layer separating Bluetooth Classic SPP (Android native `ThermalPrinterHandler`), USB Host/OTG (`UsbManager`), and LAN TCP/IP (`Socket`).
- **ESC/POS Generator & Templates**: 58mm & 80mm receipt templates for Sales, Shift Reports, and Test Print with left/center/right alignment, Rupiah formatting, and auto-cut.
- **Print Job Queue & Reprint**: Persistent `print_jobs` (`pending`/`success`/`failed`) with retry support, Print Preview dialog, and Reprint from POS history without creating new transactions.
- **MLKit Barcode Fix**: Added `com.google.mlkit.vision.DEPENDENCIES=barcode` in `AndroidManifest.xml` and preserved native Kotlin files during CI builds.
- Added unit and widget tests for Phase 4 (`esc_pos_and_printer_test.dart`, `printer_page_widget_test.dart`).

## [0.3.0] - Phase 3: POS & Cash Shift (2026-12-23)

### Added
- **Cash Shift (`cash_shift`)**: Open shift, active shift summary, cash in/cash out, close shift with expected cash formula (`opening + cashSales + cashIn - cashOut - cashRefunds`) and difference tracking, plus read-only closed shift enforcement.
- **POS Cashier (`pos`)**: Responsive Smartphone (catalog + cart switcher) & Tablet (split-view catalog + cart) layout, barcode scan to cart, item & transaction discounts, tax, extra fee, customer selector, Hold/Draft & Resume, single & Split Payment (Tunai, Transfer, QRIS, Debit, Kredit, E-Wallet), anti-double-submission lock, and single-DB-transaction atomic checkout with historical snapshots and stock movements.
- **Barcode Scanner Fix**: Added `errorBuilder`, `DetectionSpeed.noDuplicates`, and safe torch handling in `BarcodeScannerPage`.
- Added unit and widget tests for Phase 3 (`pos_and_shift_test.dart`, `pos_page_widget_test.dart`).

## [0.2.0] - Phase 2: Master Data (2026-12-23)

### Added
- **Categories & Units**: Full offline CRUD with unique unit code validation and RBAC enforcement.
- **Products, Multi-Barcode & Variants**: Full CRUD with unique SKU/barcode validation, local product image storage, product variants, and multi-barcode search.
- **Barcode Scanner**: Camera scanner (`mobile_scanner`) with flashlight toggle and manual barcode fallback.
- **CSV / Excel Import & Excel Export**: `ProductImportExportService` using `csv` and `excel` packages.
- **Customers & Suppliers**: Full CRUD with general customer (`Pelanggan Umum`) protection and transaction total aggregation.
- Added unit and widget tests for Phase 2 (`master_data_test.dart`, `products_page_widget_test.dart`).

## [0.1.0] - Phase 1: Foundation (2026-12-23)

### Added
- Initialized `retail-pos-android` repository with Feature-First Clean Architecture.
- Added complete system documentation, ERD & SQLite database schema, business rules, and cloud build guide.
- Configured GitHub Actions workflows: `flutter-ci.yml`, `android-build.yml`, and `android-release.yml`.
- Implemented SQLite Drift database (`AppDatabase`) with all core tables (`users`, `roles`, `permissions`, `role_permissions`, `user_sessions`, `store_settings`, `app_settings`, `audit_logs`, `sync_outbox`, `schema_migrations`, plus master/transaction/inventory/cash/printer schemas), WAL mode, and foreign key enforcement.
- Implemented `PasswordHasher` (PBKDF2-HMAC-SHA256 with random salt) and `PermissionGuard` for business-logic RBAC enforcement.
- Implemented Authentication (Username/Password login, PIN login, auto-lock, logout, initial Owner setup/seeding).
- Implemented Role-Based Access Control (`OWNER`, `ADMIN`, `CASHIER`) and User Management foundation.
- Implemented Responsive App Shell (Smartphone Bottom Navigation & Tablet Navigation Rail) with Light/Dark theme.
- Implemented Phase 1 Dashboard with date range filter and live database metrics.
- Added unit tests and widget tests for Phase 1.
