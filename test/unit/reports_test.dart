import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/cash_shift/data/repositories/local_cash_shift_repository.dart';
import 'package:retail_pos/features/pos/data/repositories/local_pos_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/reports/data/repositories/local_report_repository.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';
import 'package:retail_pos/features/reports/infrastructure/report_export_service.dart';
import 'package:retail_pos/features/returns/data/repositories/local_return_repository.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/users/data/repositories/local_user_repository.dart';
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
  late AppDatabase db;
  late LocalAuthRepository authRepo;
  late LocalUserRepository userRepo;
  late LocalProductRepository productRepo;
  late LocalCashShiftRepository shiftRepo;
  late LocalPosRepository posRepo;
  late LocalReturnRepository returnRepo;
  late LocalReportRepository reportRepo;
  late UserEntity owner;
  late UserEntity cashier;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final storage = _MemStorage();
    final deviceSvc = DeviceIdService(storage);
    final auditSvc = AuditLogService(db: db, deviceIdService: deviceSvc);

    authRepo = LocalAuthRepository(
      db: db,
      secureStorage: storage,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    userRepo = LocalUserRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    productRepo = LocalProductRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    shiftRepo = LocalCashShiftRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    posRepo = LocalPosRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    returnRepo = LocalReturnRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    reportRepo = LocalReportRepository(db);

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Laporan',
      fullName: 'Owner',
      username: 'owner',
      password: 'password123',
      pin: '1234',
    );
    await userRepo.createUser(
      actor: owner,
      username: 'kasir',
      fullName: 'Kasir',
      roleId: 'role-cashier',
      password: 'password123',
      pin: '4321',
    );
    cashier = await authRepo.loginWithPassword(
      username: 'kasir',
      password: 'password123',
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('Report aggregates net sales, returns, void, profit, and exports PDF/Excel',
      () async {
    final shift = await shiftRepo.openShift(actor: owner, openingCash: 100000);
    final prodA = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'A-1',
        name: 'Produk Laris',
        costPrice: 6000,
        sellPrice: 10000,
        stockQty: 20,
      ),
    );
    await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'B-1',
        name: 'Produk Tidak Laku',
        costPrice: 5000,
        sellPrice: 9000,
        stockQty: 5,
      ),
    );

    // Sale 1: 3 units = 30000 (COGS 18000)
    final sale1 = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      items: [
        CartItem(
          productId: prodA.id,
          productName: prodA.name,
          sku: prodA.sku,
          sellPrice: 10000,
          costPrice: 6000,
          qty: 3,
          availableStock: 20,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 30000),
      ],
    );

    // Sale 2: voided (should be excluded from grossSales, counted in voidedTransactions)
    final sale2 = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      items: [
        CartItem(
          productId: prodA.id,
          productName: prodA.name,
          sku: prodA.sku,
          sellPrice: 10000,
          costPrice: 6000,
          qty: 1,
          availableStock: 17,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.qris, amount: 10000),
      ],
    );
    await returnRepo.voidSale(
      actor: owner,
      saleId: sale2.id,
      reason: 'Batal',
    );

    // Return 1 unit from sale1 = refund 10000 -> net sales 20000, net COGS 12000, profit 8000
    final retItems = await returnRepo.getReturnableItemsForSale(sale1.id);
    await returnRepo.createReturn(
      actor: owner,
      saleId: sale1.id,
      items: [
        ReturnItemInput(
          saleItemId: retItems.first.saleItemId,
          productId: prodA.id,
          qty: 1,
          condition: 'good',
          refundAmount: 10000,
        ),
      ],
      reason: 'Kembali 1',
      refundMethod: 'cash',
    );

    final filter = ReportFilter(
      dateRange: DateRangeFilter.fromPreset(DateFilterPreset.today),
    );

    // Cashier is denied reportsView
    expect(
      () => reportRepo.generateReport(actor: cashier, filter: filter),
      throwsA(isA<PermissionDeniedFailure>()),
    );

    final report = await reportRepo.generateReport(actor: owner, filter: filter);
    expect(report.grossSales, 30000);
    expect(report.totalReturnsRefund, 10000);
    expect(report.netSales, 20000);
    expect(report.cogsTotal, 12000);
    expect(report.grossProfit, 8000);
    expect(report.completedTransactions, 1);
    expect(report.voidedTransactions, 1);
    expect(report.topSellingProducts.first.productName, 'Produk Laris');
    expect(report.unsoldProducts.first.productName, 'Produk Tidak Laku');

    final exportSvc = ReportExportService();
    final pdfBytes = await exportSvc.exportToPdfBytes(
      storeName: 'Toko Laporan',
      report: report,
      includeProfit: true,
    );
    expect(pdfBytes.isNotEmpty, isTrue);

    final excelBytes = exportSvc.exportToExcelBytes(
      report: report,
      includeProfit: true,
    );
    expect(excelBytes.isNotEmpty, isTrue);
  });
}
