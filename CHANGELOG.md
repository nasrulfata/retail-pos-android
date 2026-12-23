# Changelog

All notable changes to **Retail POS** will be documented in this file.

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
