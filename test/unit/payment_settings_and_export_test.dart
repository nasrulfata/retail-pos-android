import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/printer/infrastructure/esc_pos_generator.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';
import 'package:retail_pos/features/reports/infrastructure/report_export_service.dart';
import 'package:retail_pos/features/settings/data/repositories/local_payment_settings_repository.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

class _FakeDeviceIdService implements DeviceIdService {
  @override
  Future<String> getOrCreateDeviceId() async => 'test-device-id';
}

void main() {
  late AppDatabase db;
  late LocalPaymentSettingsRepository paymentRepo;
  late UserEntity ownerActor;
  late UserEntity cashierActor;

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.users).insert(
          UsersCompanion.insert(
            id: 'owner-1',
            username: 'owner',
            fullName: 'Owner Toko',
            passwordHash: 'hash',
            roleId: 'role-owner',
            isActive: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
    final audit = AuditLogService(
      db: db,
      deviceIdService: _FakeDeviceIdService(),
    );
    paymentRepo = LocalPaymentSettingsRepository(db: db, auditLogService: audit);

    ownerActor = const UserEntity(
      id: 'owner-1',
      fullName: 'Owner Toko',
      username: 'owner',
      roleId: 'role-owner',
      roleCode: RoleCode.owner,
      roleName: 'Owner',
      isActive: true,
      hasPin: true,
      permissions: {PermissionCode.settingsManage},
    );
    cashierActor = const UserEntity(
      id: 'cashier-1',
      fullName: 'Kasir Satu',
      username: 'kasir1',
      roleId: 'role-cashier',
      roleCode: RoleCode.cashier,
      roleName: 'Cashier',
      isActive: true,
      hasPin: true,
      permissions: {PermissionCode.posAccess},
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('PaymentSettings seeds default methods and enforces RBAC + bank/QRIS CRUD', () async {
    final initialMethods = await paymentRepo.getPaymentMethods();
    expect(initialMethods.any((m) => m.code == 'cash' && m.isActive), isTrue);
    expect(initialMethods.any((m) => m.code == 'transfer'), isTrue);
    expect(initialMethods.any((m) => m.code == 'qris'), isTrue);

    await expectLater(
      () => paymentRepo.setPaymentMethodActive(
        actor: cashierActor,
        methodId: initialMethods.first.id,
        isActive: false,
      ),
      throwsA(isA<PermissionDeniedFailure>()),
    );

    final b1 = await paymentRepo.saveBankAccount(
      actor: ownerActor,
      bankName: 'BCA',
      accountHolder: 'Toko Maju',
      accountNumber: '1234567890',
      isActive: true,
      isDefault: true,
    );

    final b2 = await paymentRepo.saveBankAccount(
      actor: ownerActor,
      bankName: 'BRI',
      accountHolder: 'Toko Maju',
      accountNumber: '9876543210',
      isActive: true,
      isDefault: true,
    );

    final banks = await paymentRepo.getBankAccounts();
    expect(banks.length, 2);
    expect(b1.bankName, 'BCA');
    expect(banks.where((b) => b.isDefault).single.id, b2.id);

    await paymentRepo.saveQrisConfig(
      actor: ownerActor,
      merchantName: 'Toko Maju QRIS',
      ownerName: 'Owner Toko',
      description: 'Scan sebelum bayar',
      isActive: true,
      isDefault: true,
    );

    final qrisList = await paymentRepo.getQrisConfigs();
    expect(qrisList.length, 1);
    expect(qrisList.first.merchantName, 'Toko Maju QRIS');

    await paymentRepo.setShowPaymentInfoOnReceipt(
      actor: ownerActor,
      show: true,
    );
    expect(await paymentRepo.getShowPaymentInfoOnReceipt(), isTrue);
  });

  test('ReportExportService exports PDF, Excel, and CSV and verifies saved file', () async {
    final service = ReportExportService();
    final filter = ReportFilter(
      dateRange: DateRangeFilter.fromPreset(DateFilterPreset.today),
    );
    final report = ComprehensiveReportEntity(
      filter: filter,
      grossSales: 250000,
      totalDiscounts: 10000,
      totalReturnsRefund: 0,
      netSales: 240000,
      cogsTotal: 150000,
      grossProfit: 90000,
      completedTransactions: 3,
      voidedTransactions: 0,
      totalPurchases: 100000,
      totalCashIn: 50000,
      totalCashOut: 20000,
      dailySales: const [],
      unsoldProducts: const [],
      topSellingProducts: const [
        ProductSalesReportItem(
          productId: 'p1',
          sku: 'SKU01',
          productName: 'Kopi Susu',
          qtySold: 5,
          revenue: 100000,
          grossProfit: 40000,
          currentStock: 20,
        ),
      ],
      cashierPerformance: const [
        CashierPerformanceItem(
          cashierId: 'c1',
          cashierName: 'Kasir 1',
          transactionCount: 3,
          totalSales: 240000,
        ),
      ],
      paymentMethodTotals: const {'cash': 140000, 'qris': 100000},
    );

    final tempDir = Directory.systemTemp.createTempSync('retail_pos_export_test');
    try {
      final pdfBytes = await service.exportToPdfBytes(
        storeName: 'Toko Test',
        report: report,
        includeProfit: true,
        kind: ReportExportKind.penjualan,
      );
      final xlsxBytes = service.exportToExcelBytes(
        report: report,
        includeProfit: true,
        kind: ReportExportKind.keuntungan,
      );
      final csvBytes = service.exportToCsvBytes(
        report: report,
        includeProfit: true,
        kind: ReportExportKind.transaksi,
      );

      final pdfSaved = await service.saveExportFile(
        fileName: service.buildExportFileName(
          kind: ReportExportKind.penjualan,
          format: ReportExportFormat.pdf,
        ),
        mimeType: ReportExportFormat.pdf.mimeType,
        bytes: pdfBytes,
        customDirectoryPath: tempDir.path,
      );
      final xlsxSaved = await service.saveExportFile(
        fileName: service.buildExportFileName(
          kind: ReportExportKind.keuntungan,
          format: ReportExportFormat.xlsx,
        ),
        mimeType: ReportExportFormat.xlsx.mimeType,
        bytes: xlsxBytes,
        customDirectoryPath: tempDir.path,
      );
      final csvSaved = await service.saveExportFile(
        fileName: service.buildExportFileName(
          kind: ReportExportKind.transaksi,
          format: ReportExportFormat.csv,
        ),
        mimeType: ReportExportFormat.csv.mimeType,
        bytes: csvBytes,
        customDirectoryPath: tempDir.path,
      );

      expect(File(p.join(tempDir.path, pdfSaved.fileName)).existsSync(), isTrue);
      expect(File(p.join(tempDir.path, xlsxSaved.fileName)).existsSync(), isTrue);
      expect(File(p.join(tempDir.path, csvSaved.fileName)).existsSync(), isTrue);
      expect(pdfSaved.fileSizeBytes, greaterThan(0));
      expect(xlsxSaved.fileSizeBytes, greaterThan(0));
      expect(csvSaved.fileSizeBytes, greaterThan(0));
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('EscPosGenerator prints optional payment info lines on sale receipt', () {
    final generator = EscPosGenerator();
    final sale = SaleEntity(
      id: 'sale-1',
      invoiceNumber: 'INV/2026/12/000001',
      cashierId: 'c1',
      status: 'completed',
      subtotal: 50000,
      discountAmount: 0,
      taxAmount: 0,
      extraFee: 0,
      totalAmount: 50000,
      paidAmount: 50000,
      changeAmount: 0,
      notes: '',
      createdAt: DateTime(2026, 12, 27, 10),
      items: const [
        CartItem(
          productId: 'p1',
          productName: 'Teh Botol',
          sku: 'TB01',
          sellPrice: 5000,
          costPrice: 3000,
          qty: 10,
          availableStock: 20,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.transfer, amount: 50000),
      ],
    );

    final output = generator.buildSaleReceipt(
      store: const ReceiptStoreInfo(storeName: 'Toko Jaya'),
      sale: sale,
      cashierName: 'Kasir 1',
      paymentInfoLines: const ['Transfer: BCA 1234567890', 'a.n. Toko Jaya'],
    );
    expect(output.previewText, contains('Transfer: BCA 1234567890'));
    expect(output.previewText, contains('a.n. Toko Jaya'));
  });
}
