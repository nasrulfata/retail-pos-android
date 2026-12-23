# Database Schema & ERD – Retail POS

Database menggunakan **SQLite** melalui **Drift ORM** dengan:
- Primary Key: `id` (`TEXT` UUID v4).
- Timestamps: `created_at`, `updated_at`, `deleted_at` (`INTEGER` epoch milliseconds).
- Nominal Rupiah: `INTEGER` (Rupiah penuh).
- Foreign Keys: `PRAGMA foreign_keys = ON`.
- Journal Mode: `PRAGMA journal_mode = WAL`.
- Cloud-Sync Ready columns: `sync_status` (`pending` / `synced` / `conflict`), `device_id`, `source_device_id`.

## Entity Relationship Diagram (ERD)

```mermaid
erDiagram
    ROLES ||--o{ USERS : assigns
    ROLES ||--o{ ROLE_PERMISSIONS : has
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : granted_to
    USERS ||--o{ USER_SESSIONS : creates
    USERS ||--o{ CASH_SHIFTS : opens
    USERS ||--o{ SALES : processes
    USERS ||--o{ AUDIT_LOGS : generates

    CATEGORIES ||--o{ PRODUCTS : categorizes
    UNITS ||--o{ PRODUCTS : measures
    PRODUCTS ||--o{ PRODUCT_VARIANTS : has
    PRODUCTS ||--o{ PRODUCT_BARCODES : identified_by

    CUSTOMERS ||--o{ SALES : places
    CASH_SHIFTS ||--o{ SALES : records
    SALES ||--o{ SALE_ITEMS : contains
    SALES ||--o{ SALE_PAYMENTS : paid_by
    SALES ||--o{ RETURNS : reversed_by
    RETURNS ||--o{ RETURN_ITEMS : includes

    SUPPLIERS ||--o{ PURCHASES : supplies
    PURCHASES ||--o{ PURCHASE_ITEMS : contains

    PRODUCTS ||--o{ STOCK_MOVEMENTS : tracks
    STOCK_OPNAMES ||--o{ STOCK_OPNAME_ITEMS : audits
    CASH_SHIFTS ||--o{ CASH_TRANSACTIONS : logs
    CASH_SHIFTS ||--o{ EXPENSES : records
    PRINTERS ||--o{ PRINT_JOBS : queues
```

## Daftar Tabel (32 Tabel)

### 1. AUTH
- `users`: `id`, `username` (UNIQUE), `full_name`, `role_id` (FK), `password_hash`, `pin_hash`, `is_active`, `last_login_at`, timestamps, sync metadata.
- `roles`: `id`, `code` (`OWNER`, `ADMIN`, `CASHIER`, UNIQUE), `name`, `description`, `is_system`, timestamps.
- `permissions`: `id`, `code` (UNIQUE), `module`, `description`.
- `role_permissions`: `id`, `role_id` (FK), `permission_id` (FK), UNIQUE(`role_id`, `permission_id`).
- `user_sessions`: `id`, `user_id` (FK), `device_id`, `login_method` (`password`/`pin`), `started_at`, `ended_at`, `is_locked`, `is_active`.

### 2. MASTER
- `categories`: `id`, `name`, `description`, `is_active`, timestamps, sync metadata.
- `units`: `id`, `code`, `name`, `is_active`, timestamps, sync metadata.
- `products`: `id`, `sku` (UNIQUE), `barcode`, `name`, `category_id` (FK), `unit_id` (FK), `cost_price` (INT), `sell_price` (INT), `wholesale_price` (INT), `stock_qty` (REAL/INT-scaled), `min_stock`, `description`, `image_path`, `is_active`, `has_variants`, timestamps, sync metadata.
- `product_variants`: `id`, `product_id` (FK), `sku`, `barcode`, `name`, `cost_price`, `sell_price`, `stock_qty`, `is_active`, timestamps, sync metadata.
- `product_barcodes`: `id`, `product_id` (FK), `variant_id` (FK nullable), `barcode` (UNIQUE), `is_primary`, timestamps.
- `customers`: `id`, `code` (UNIQUE), `name`, `phone`, `address`, `notes`, `is_general`, timestamps, sync metadata.
- `suppliers`: `id`, `code` (UNIQUE), `name`, `phone`, `address`, `notes`, timestamps, sync metadata.

### 3. TRANSACTIONS
- `sales`: `id`, `invoice_number` (UNIQUE), `shift_id` (FK), `cashier_id` (FK), `customer_id` (FK nullable), `status` (`draft`/`held`/`completed`/`voided`), `subtotal`, `discount_amount`, `tax_amount`, `extra_fee`, `total_amount`, `paid_amount`, `change_amount`, `notes`, `completed_at`, timestamps, sync metadata.
- `sale_items`: `id`, `sale_id` (FK), `product_id` (FK), `variant_id` (FK nullable), **snapshot** (`product_name`, `sku`, `barcode`, `sell_price`, `cost_price`), `qty`, `discount_amount`, `tax_amount`, `line_total`.
- `sale_payments`: `id`, `sale_id` (FK), `method` (`cash`/`transfer`/`qris`/`debit`/`credit`/`ewallet`), `amount`, `reference_no`, `paid_at`.
- `purchases`: `id`, `purchase_number` (UNIQUE), `supplier_id` (FK), `user_id` (FK), `status`, `subtotal`, `discount_amount`, `total_amount`, `paid_amount`, `purchased_at`, timestamps, sync metadata.
- `purchase_items`: `id`, `purchase_id` (FK), `product_id` (FK), `variant_id` (FK nullable), `product_name`, `sku`, `qty`, `buy_price`, `discount_amount`, `line_total`.
- `returns`: `id`, `return_number` (UNIQUE), `sale_id` (FK), `user_id` (FK), `reason`, `refund_amount`, `refund_method`, `returned_at`, timestamps, sync metadata.
- `return_items`: `id`, `return_id` (FK), `sale_item_id` (FK), `product_id` (FK), `qty`, `condition` (`good`/`damaged`), `restocked`, `refund_amount`.

### 4. INVENTORY
- `stock_movements`: `id`, `product_id` (FK), `variant_id` (FK nullable), `movement_type` (`sale`/`purchase`/`return_in`/`return_out`/`adjustment`/`opname`/`void_reversal`), `reference_type`, `reference_id`, `qty_change`, `stock_before`, `stock_after`, `cost_price`, `notes`, `user_id` (FK), `created_at`.
- `stock_opnames`: `id`, `opname_number` (UNIQUE), `user_id` (FK), `status`, `notes`, `opname_at`, timestamps.
- `stock_opname_items`: `id`, `opname_id` (FK), `product_id` (FK), `system_qty`, `physical_qty`, `difference_qty`, `notes`.

### 5. CASH
- `cash_shifts`: `id`, `cashier_id` (FK), `device_id`, `opening_cash`, `expected_cash`, `actual_cash`, `difference_cash`, `status` (`open`/`closed`), `opened_at`, `closed_at`, `notes`, timestamps.
- `cash_transactions`: `id`, `shift_id` (FK), `type` (`cash_in`/`cash_out`), `amount`, `description`, `user_id` (FK), `created_at`.
- `expenses`: `id`, `shift_id` (FK nullable), `category`, `amount`, `description`, `user_id` (FK), `spent_at`, timestamps.

### 6. SYSTEM
- `store_settings`: `id`, `store_name`, `address`, `phone`, `receipt_header`, `receipt_footer`, `logo_path`, `tax_percent`, `allow_negative_stock`, `auto_lock_minutes`, `updated_at`.
- `app_settings`: `key` (PK), `value`, `updated_at`.
- `printers`: `id`, `name`, `connection_type` (`bluetooth`/`usb`/`lan`), `address`, `port`, `paper_width` (`58`/`80`), `is_default`, `auto_cut`, `encoding`, timestamps.
- `print_jobs`: `id`, `printer_id` (FK nullable), `reference_type`, `reference_id`, `payload_base64`, `status` (`pending`/`success`/`failed`), `error_message`, `attempts`, `created_at`, `updated_at`.
- `audit_logs`: `id`, `user_id` (FK nullable), `action`, `entity_type`, `entity_id`, `details_json`, `device_id`, `created_at`.
- `sync_outbox`: `id`, `entity_type`, `entity_id`, `operation` (`insert`/`update`/`delete`), `payload_json`, `status`, `retry_count`, `created_at`.
- `schema_migrations`: `version` (PK), `description`, `applied_at`.
