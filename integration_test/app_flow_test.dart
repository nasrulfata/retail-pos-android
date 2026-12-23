import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/backup/infrastructure/backup_service.dart';
import 'package:retail_pos/features/cash_shift/data/repositories/local_cash_shift_repository.dart';
import 'package:retail_pos/features/categories/data/repositories/local_category_repository.dart';
import 'package:retail_pos/features/pos/data/repositories/local_pos_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/purchases/data/repositories/local_purchase_repository.dart';
import 'package:retail_pos/features/purchases/domain/entities/purchase_entities.dart';
import 'package:retail_pos/features/reports/data/repositories/local_report_repository.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';
import 'package:retail_pos/features/reports/infrastructure/report_export_service.dart';
import 'package:retail_pos/features/returns/data/repositories/local_return_repository.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/suppliers/data/repositories/local_supplier_repository.dart';
import 'package:retail_pos/features/units/data/repositories/local_unit_repository.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

class _MemStorage extends SecureStorageService {
  final Map<String, String> _m = {};
  @override
  Future<String?> getDeviceId() async => _m['d'];
  @override
  Future<void> saveDeviceId(String id) async => _m['d'] = id;
  @override
  Future<String?> getActiveSessionId() async => _m['s'];
  @override
  Future<void> saveActiveSessionId(String id) async => _m['s'] = id;
  @override
  Future<void> clearActiveSessionId() async => _m.remove('s');
}

void main() {
  testWidgets(
      'End-to-end offline Retail POS flow: Auth -> Master -> Shift -> Purchase -> POS -> Return -> Report -> Backup/Restore',
      (tester) async {
    final tempDir = await Directory.systemTemp.createTemp('retail_pos_e2e_');
    final dbPath = p.join(tempDir.path, 'retail_pos.db');
    final backupDir = p.join(tempDir.path, 'backups');

    final db = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
    final storage = _MemStorage();
    final deviceSvc = DeviceIdService(storage);
    final auditSvc = AuditLogService(db: db, deviceIdService: deviceSvc);

    final authRepo = LocalAuthRepository(
      db: db,
      secureStorage: storage,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final categoryRepo = LocalCategoryRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final unitRepo = LocalUnitRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final productRepo = LocalProductRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final supplierRepo = LocalSupplierRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final purchaseRepo = LocalPurchaseRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final shiftRepo = LocalCashShiftRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final posRepo = LocalPosRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final returnRepo = LocalReturnRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    final reportRepo = LocalReportRepository(db);
    final backupSvc = BackupService(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
      resolveDbPath: () async => dbPath,
      resolveBackupDir: () async => backupDir,
    );

    try {
      // 1. Setup Owner & Login
      final owner = await authRepo.setupInitialOwner(
        storeName: 'Toko Retail Sejahtera',
        fullName: 'Owner Utama',
        username: 'owner',
        password: 'password123',
        pin: '123456',
      );

      // 2. Master Data
      final cat = await categoryRepo.create(actor: owner, name: 'Sembako');
      final unit =
          await unitRepo.create(actor: owner, code: 'PCS', name: 'Pieces');
      final sup = await supplierRepo.create(
        actor: owner,
        code: 'SUP-01',
        name: 'PT Distributor',
      );
      final prod = await productRepo.create(
        actor: owner,
        input: ProductInput(
          sku: 'BRS-01',
          barcode: '8991001001',
          name: 'Beras Premium 5kg',
          categoryId: cat.id,
          unitId: unit.id,
          costPrice: 60000,
          sellPrice: 75000,
          stockQty: 10,
          minStock: 3,
        ),
      );

      // 3. Purchase (10 + 10 = 20, Moving Weighted Avg HPP = 65000)
      await purchaseRepo.createPurchase(
        actor: owner,
        supplierId: sup.id,
        items: [
          PurchaseItemInput(
            productId: prod.id,
            productName: prod.name,
            sku: prod.sku,
            qty: 10,
            buyPrice: 70000,
          ),
        ],
        paidAmount: 700000,
      );
      expect((await productRepo.getById(prod.id))?.stockQty, 20);
      expect((await productRepo.getById(prod.id))?.costPrice, 65000);

      // 4. Open Shift & POS Split-Payment Checkout (4 units = 300.000)
      final shift =
          await shiftRepo.openShift(actor: owner, openingCash: 100000);
      final sale = await posRepo.checkout(
        actor: owner,
        shiftId: shift.id,
        items: [
          CartItem(
            productId: prod.id,
            productName: prod.name,
            sku: prod.sku,
            barcode: prod.barcode,
            sellPrice: 75000,
            costPrice: 65000,
            qty: 4,
            availableStock: 20,
          ),
        ],
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 200000),
          PaymentEntry(method: PaymentMethod.qris, amount: 100000),
        ],
      );
      expect((await productRepo.getById(prod.id))?.stockQty, 16);

      // 5. Return 1 unit (good condition -> stock 17, cash refund 75.000)
      final retItems = await returnRepo.getReturnableItemsForSale(sale.id);
      await returnRepo.createReturn(
        actor: owner,
        saleId: sale.id,
        items: [
          ReturnItemInput(
            saleItemId: retItems.first.saleItemId,
            productId: prod.id,
            qty: 1,
            condition: 'good',
            refundAmount: 75000,
          ),
        ],
        reason: 'Kemasan tertukar',
        refundMethod: 'cash',
      );
      expect((await productRepo.getById(prod.id))?.stockQty, 17);

      // 6. Close Shift (100000 + 200000 - 75000 = 225000 expected)
      final closedShift = await shiftRepo.closeShift(
        actor: owner,
        shiftId: shift.id,
        actualCash: 225000,
      );
      expect(closedShift.expectedCash, 225000);
      expect(closedShift.differenceCash, 0);

      // 7. Report & Export PDF/Excel
      final report = await reportRepo.generateReport(
        actor: owner,
        filter: ReportFilter(
          dateRange: DateRangeFilter.fromPreset(DateFilterPreset.today),
        ),
      );
      expect(report.netSales, 225000);
      expect(report.grossProfit, 30000); // 3 * (75000 - 65000)

      final exportSvc = ReportExportService();
      final pdf = await exportSvc.exportToPdfBytes(
        storeName: 'Toko Retail Sejahtera',
        report: report,
        includeProfit: true,
      );
      final xlsx = exportSvc.exportToExcelBytes(
        report: report,
        includeProfit: true,
      );
      expect(pdf.isNotEmpty, isTrue);
      expect(xlsx.isNotEmpty, isTrue);

      // 8. Backup & Safe Restore
      final backup = await backupSvc.createBackup(actor: owner);
      final safety = await backupSvc.restoreBackup(
        actor: owner,
        backupFilePath: backup.filePath,
      );
      expect(File(safety.filePath).existsSync(), isTrue);
    } finally {
      await db.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
