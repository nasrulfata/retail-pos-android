import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/printer/data/repositories/local_printer_repository.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';
import 'package:retail_pos/features/printer/infrastructure/esc_pos_generator.dart';
import 'package:retail_pos/features/printer/infrastructure/print_service.dart';
import 'package:retail_pos/features/printer/infrastructure/printer_transport.dart';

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

class _FakeTransport implements ThermalPrinterTransport {
  bool shouldFail = false;
  final List<List<int>> sentPayloads = [];

  @override
  Future<void> sendBytes(PrinterDeviceEntity printer, List<int> bytes) async {
    if (shouldFail) {
      throw const DatabaseFailure('Printer offline', code: 'PRINTER_OFFLINE');
    }
    sentPayloads.add(bytes);
  }

  @override
  Future<void> testConnection(PrinterDeviceEntity printer) async {
    if (shouldFail) {
      throw const DatabaseFailure('Timeout', code: 'PRINTER_TIMEOUT');
    }
  }
}

void main() {
  late AppDatabase db;
  late LocalAuthRepository authRepo;
  late LocalPrinterRepository printerRepo;
  late UserEntity owner;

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
    printerRepo = LocalPrinterRepository(db: db, auditLogService: auditSvc);

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Printer',
      fullName: 'Owner',
      username: 'owner',
      password: 'password123',
      pin: '1234',
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('EscPosGenerator formats 58mm and 80mm sale & shift receipts', () {
    final generator = EscPosGenerator();
    const store = ReceiptStoreInfo(
      storeName: 'TOKO MAJU',
      address: 'Jl. Merdeka 10',
      phone: '08123456789',
    );
    final sale = SaleEntity(
      id: 's1',
      invoiceNumber: 'INV-20261223-0001',
      cashierId: 'u1',
      status: 'completed',
      subtotal: 35000,
      discountAmount: 2000,
      taxAmount: 0,
      extraFee: 0,
      totalAmount: 33000,
      paidAmount: 50000,
      changeAmount: 17000,
      notes: '',
      createdAt: DateTime(2026, 12, 23, 10, 0),
      completedAt: DateTime(2026, 12, 23, 10, 0),
      items: const [
        CartItem(
          productId: 'p1',
          productName: 'Kopi Susu',
          sku: 'KP-1',
          sellPrice: 10000,
          costPrice: 6000,
          qty: 2,
          availableStock: 10,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 50000),
      ],
    );

    final out58 = generator.buildSaleReceipt(
      store: store,
      sale: sale,
      cashierName: 'Admin',
      paperWidth: 58,
      autoCut: true,
    );
    expect(out58.bytes.take(2), [0x1B, 0x40]); // ESC @
    expect(out58.bytes.sublist(out58.bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]); // Cut
    expect(out58.previewText, contains('INV-20261223-0001'));
    expect(out58.previewText, contains('33.000'));
    expect(out58.previewText, contains('17.000'));

    final out80 = generator.buildShiftReceipt(
      store: store,
      summary: ShiftSummaryEntity(
        shift: CashShiftEntity(
          id: 'sh1',
          cashierId: 'u1',
          cashierName: 'Admin',
          openingCash: 100000,
          expectedCash: 150000,
          status: 'open',
          openedAt: DateTime(2026, 12, 23, 8, 0),
          notes: '',
        ),
        cashSalesTotal: 50000,
        nonCashSalesTotal: 0,
        cashInTotal: 0,
        cashOutTotal: 0,
        cashRefundTotal: 0,
        expectedCash: 150000,
        transactionCount: 1,
        paymentBreakdown: const {'cash': 50000},
        cashTransactions: const [],
      ),
      paperWidth: 80,
      autoCut: false,
    );
    expect(out80.previewText, contains('LAPORAN SHIFT KASIR'));
    expect(out80.previewText, contains('150.000'));
  });

  test('PrintService logs failed jobs when offline and succeeds on retry',
      () async {
    final lanFake = _FakeTransport()..shouldFail = true;
    final printService = PrintService(
      repository: printerRepo,
      generator: EscPosGenerator(),
      lanTransport: lanFake,
      bluetoothTransport: _FakeTransport(),
      usbTransport: _FakeTransport(),
    );

    final printer = await printerRepo.savePrinter(
      actor: owner,
      name: 'Kasir LAN',
      connectionType: PrinterConnectionType.lan,
      address: '192.168.1.200',
      isDefault: true,
    );

    // Offline printer fails gracefully without throwing
    final failResult = await printService.testPrint(printer);
    expect(failResult.success, isFalse);

    var jobs = await printerRepo.getPrintJobs();
    expect(jobs.length, 1);
    expect(jobs.first.status, 'failed');

    // Bring printer back online and retry
    lanFake.shouldFail = false;
    final retryResult = await printService.retryPrintJob(jobs.first);
    expect(retryResult.success, isTrue);
    expect(lanFake.sentPayloads.length, 1);

    jobs = await printerRepo.getPrintJobs();
    expect(jobs.first.status, 'success');
  });
}
