/// Role codes stored in `roles.code`.
abstract final class RoleCode {
  static const String owner = 'OWNER';
  static const String admin = 'ADMIN';
  static const String cashier = 'CASHIER';
}

/// Granular permission codes enforced at the business-logic layer.
abstract final class PermissionCode {
  // Dashboard
  static const String dashboardView = 'dashboard.view';

  // POS & Sales
  static const String posAccess = 'pos.access';
  static const String posDiscount = 'pos.discount';
  static const String posVoid = 'pos.void';
  static const String posNegativeStock = 'pos.negative_stock';

  // Products & Master Data
  static const String productsView = 'products.view';
  static const String productsManage = 'products.manage';
  static const String customersManage = 'customers.manage';
  static const String suppliersManage = 'suppliers.manage';

  // Inventory & Purchases
  static const String inventoryView = 'inventory.view';
  static const String inventoryAdjust = 'inventory.adjust';
  static const String purchasesManage = 'purchases.manage';
  static const String returnsManage = 'returns.manage';

  // Cash & Shift
  static const String shiftManageOwn = 'shift.manage_own';
  static const String shiftViewAll = 'shift.view_all';
  static const String cashTransactionManage = 'cash.transaction_manage';

  // Reports
  static const String reportsView = 'reports.view';
  static const String reportsProfitView = 'reports.profit_view';

  // System & Security
  static const String usersManage = 'users.manage';
  static const String rolesManage = 'roles.manage';
  static const String printerManage = 'printer.manage';
  static const String backupRestore = 'backup.restore';
  static const String settingsManage = 'settings.manage';
  static const String auditLogsView = 'audit_logs.view';

  static const List<String> all = [
    dashboardView,
    posAccess,
    posDiscount,
    posVoid,
    posNegativeStock,
    productsView,
    productsManage,
    customersManage,
    suppliersManage,
    inventoryView,
    inventoryAdjust,
    purchasesManage,
    returnsManage,
    shiftManageOwn,
    shiftViewAll,
    cashTransactionManage,
    reportsView,
    reportsProfitView,
    usersManage,
    rolesManage,
    printerManage,
    backupRestore,
    settingsManage,
    auditLogsView,
  ];
}

abstract final class AppConstants {
  static const String appName = 'Retail POS';
  static const String appVersion = '1.0.0';
  static const int databaseSchemaVersion = 1;
  static const int defaultAutoLockMinutes = 15;
  static const String defaultStoreId = 'default-store';
}
