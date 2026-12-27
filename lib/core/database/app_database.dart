import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/tables/auth_tables.dart';
import 'package:retail_pos/core/database/tables/cash_tables.dart';
import 'package:retail_pos/core/database/tables/inventory_tables.dart';
import 'package:retail_pos/core/database/tables/master_tables.dart';
import 'package:retail_pos/core/database/tables/system_tables.dart';
import 'package:retail_pos/core/database/tables/transaction_tables.dart';
import 'package:retail_pos/core/utils/formatters.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    // AUTH
    Roles,
    Permissions,
    RolePermissions,
    Users,
    UserSessions,
    // MASTER
    Categories,
    Units,
    Products,
    ProductVariants,
    ProductBarcodes,
    Customers,
    Suppliers,
    // TRANSACTIONS
    Sales,
    SaleItems,
    SalePayments,
    Purchases,
    PurchaseItems,
    Returns,
    ReturnItems,
    // INVENTORY
    StockMovements,
    StockOpnames,
    StockOpnameItems,
    // CASH
    CashShifts,
    CashTransactions,
    Expenses,
    // SYSTEM
    StoreSettings,
    AppSettings,
    Printers,
    PrintJobs,
    AuditLogs,
    SyncOutbox,
    SchemaMigrations,
    PaymentMethods,
    PaymentBankAccounts,
    PaymentQrisConfigs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => AppConstants.databaseSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement('PRAGMA journal_mode = WAL;');
          await customStatement('PRAGMA synchronous = NORMAL;');
        },
        onCreate: (Migrator m) async {
          await m.createAll();
          await _seedInitialData();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.addColumn(sales, sales.invoiceGeneratedAt);
            await m.addColumn(sales, sales.invoiceStatus);
            await m.addColumn(sales, sales.storeSnapshotJson);
            await m.addColumn(sales, sales.paymentInfoSnapshotJson);
            await m.addColumn(sales, sales.customerSnapshotJson);
            await m.addColumn(sales, sales.cashierNameSnapshot);
            await into(schemaMigrations).insertOnConflictUpdate(
              SchemaMigrationsCompanion.insert(
                version: const Value(2),
                description: 'Add invoice snapshot & status columns to sales',
                appliedAt: DateTimeHelper.nowMillis(),
              ),
            );
          }
          if (from < 3) {
            await m.createTable(paymentMethods);
            await m.createTable(paymentBankAccounts);
            await m.createTable(paymentQrisConfigs);
            await _seedDefaultPaymentMethods(DateTimeHelper.nowMillis());
            await into(schemaMigrations).insertOnConflictUpdate(
              SchemaMigrationsCompanion.insert(
                version: const Value(3),
                description:
                    'Add payment_methods, payment_bank_accounts, and payment_qris_configs',
                appliedAt: DateTimeHelper.nowMillis(),
              ),
            );
          }
        },
      );

  Future<void> _seedInitialData() async {
    final now = DateTimeHelper.nowMillis();

    await transaction(() async {
      // 1. Record initial schema migration
      await into(schemaMigrations).insert(
        SchemaMigrationsCompanion.insert(
          version: const Value(AppConstants.databaseSchemaVersion),
          description: 'Initial Retail POS schema with invoice snapshots',
          appliedAt: now,
        ),
      );

      // 2. Seed Roles
      const ownerRoleId = 'role-owner';
      const adminRoleId = 'role-admin';
      const cashierRoleId = 'role-cashier';

      await batch((b) {
        b.insertAll(roles, [
          RolesCompanion.insert(
            id: ownerRoleId,
            code: RoleCode.owner,
            name: 'Owner',
            description: const Value('Akses penuh seluruh aplikasi'),
            createdAt: now,
            updatedAt: now,
          ),
          RolesCompanion.insert(
            id: adminRoleId,
            code: RoleCode.admin,
            name: 'Admin',
            description: const Value(
              'Mengelola produk, stok, pembelian, laporan, dan pengguna sesuai izin',
            ),
            createdAt: now,
            updatedAt: now,
          ),
          RolesCompanion.insert(
            id: cashierRoleId,
            code: RoleCode.cashier,
            name: 'Kasir',
            description: const Value(
              'Melakukan transaksi POS, mengelola keranjang, dan shift sendiri',
            ),
            createdAt: now,
            updatedAt: now,
          ),
        ]);
      });

      // 3. Seed Permissions
      final permRows = <PermissionsCompanion>[];
      final permIdByCode = <String, String>{};
      for (final code in PermissionCode.all) {
        final permId = 'perm-${code.replaceAll('.', '-')}';
        permIdByCode[code] = permId;
        final module = code.split('.').first;
        permRows.add(
          PermissionsCompanion.insert(
            id: permId,
            code: code,
            module: module,
            description: Value(code),
          ),
        );
      }
      await batch((b) => b.insertAll(permissions, permRows));

      // 4. Seed RolePermissions
      final rpRows = <RolePermissionsCompanion>[];

      // Owner gets all permissions
      for (final code in PermissionCode.all) {
        rpRows.add(
          RolePermissionsCompanion.insert(
            id: AppUuid.generate(),
            roleId: ownerRoleId,
            permissionId: permIdByCode[code]!,
          ),
        );
      }

      // Admin permissions
      const adminPerms = [
        PermissionCode.dashboardView,
        PermissionCode.posAccess,
        PermissionCode.posDiscount,
        PermissionCode.posVoid,
        PermissionCode.productsView,
        PermissionCode.productsManage,
        PermissionCode.customersManage,
        PermissionCode.suppliersManage,
        PermissionCode.inventoryView,
        PermissionCode.inventoryAdjust,
        PermissionCode.purchasesManage,
        PermissionCode.returnsManage,
        PermissionCode.shiftManageOwn,
        PermissionCode.shiftViewAll,
        PermissionCode.cashTransactionManage,
        PermissionCode.reportsView,
        PermissionCode.reportsProfitView,
        PermissionCode.printerManage,
      ];
      for (final code in adminPerms) {
        rpRows.add(
          RolePermissionsCompanion.insert(
            id: AppUuid.generate(),
            roleId: adminRoleId,
            permissionId: permIdByCode[code]!,
          ),
        );
      }

      // Cashier permissions
      const cashierPerms = [
        PermissionCode.dashboardView,
        PermissionCode.posAccess,
        PermissionCode.shiftManageOwn,
        PermissionCode.productsView,
        PermissionCode.cashTransactionManage,
      ];
      for (final code in cashierPerms) {
        rpRows.add(
          RolePermissionsCompanion.insert(
            id: AppUuid.generate(),
            roleId: cashierRoleId,
            permissionId: permIdByCode[code]!,
          ),
        );
      }

      await batch((b) => b.insertAll(rolePermissions, rpRows));

      // 5. Seed Default Store Settings
      await into(storeSettings).insert(
        StoreSettingsCompanion.insert(
          id: AppConstants.defaultStoreId,
          storeName: 'Toko Retail POS',
          updatedAt: now,
        ),
      );

      // 6. Seed General Customer (Pelanggan Umum)
      await into(customers).insert(
        CustomersCompanion.insert(
          id: 'customer-general',
          code: 'UMUM',
          name: 'Pelanggan Umum',
          isGeneral: const Value(true),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 7. Seed Default Payment Methods
      await _seedDefaultPaymentMethods(now);
    });
  }

  Future<void> _seedDefaultPaymentMethods(int now) async {
    final defaults = [
      ('pm-cash', 'cash', 'Tunai', 'Pembayaran uang tunai di kasir', 'payments', 1),
      ('pm-transfer', 'transfer', 'Transfer Bank', 'Transfer ke rekening bank toko', 'account_balance', 2),
      ('pm-qris', 'qris', 'QRIS', 'Pembayaran QRIS statis/manual', 'qr_code_2', 3),
      ('pm-debit', 'debit', 'Kartu Debit', 'Pembayaran mesin EDC Debit', 'credit_card', 4),
      ('pm-credit', 'credit', 'Kartu Kredit', 'Pembayaran mesin EDC Kredit', 'credit_score', 5),
      ('pm-ewallet', 'ewallet', 'E-Wallet', 'OVO, GoPay, DANA, ShopeePay', 'account_balance_wallet', 6),
      ('pm-other', 'other', 'Lainnya', 'Metode pembayaran lainnya', 'more_horiz', 7),
    ];

    await batch((b) {
      b.insertAll(
        paymentMethods,
        defaults
            .map(
              (d) => PaymentMethodsCompanion.insert(
                id: d.$1,
                code: d.$2,
                name: d.$3,
                description: Value(d.$4),
                iconName: Value(d.$5),
                isActive: Value(d.$2 != 'other'),
                sortOrder: Value(d.$6),
                createdAt: now,
                updatedAt: now,
              ),
            )
            .toList(),
        mode: InsertMode.insertOrIgnore,
      );
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'retail_pos.db'));
    return NativeDatabase.createInBackground(file);
  });
}
