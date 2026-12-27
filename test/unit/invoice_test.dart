import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/cash_shift/data/repositories/local_cash_shift_repository.dart';
import 'package:retail_pos/features/customers/data/repositories/local_customer_repository.dart';
import 'package:retail_pos/features/invoices/data/repositories/local_invoice_repository.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:retail_pos/features/invoices/infrastructure/invoice_pdf_service.dart';
import 'package:retail_pos/features/pos/data/repositories/local_pos_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/returns/data/repositories/local_return_repository.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/settings/data/repositories/local_settings_repository.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
import 'package:retail_pos/features/users/data/repositories/local_user_repository.dart';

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
  late LocalCustomerRepository customerRepo;
  late LocalSettingsRepository settingsRepo;
  late LocalCashShiftRepository shiftRepo;
  late LocalPosRepository posRepo;
  late LocalReturnRepository returnRepo;
  late LocalInvoiceRepository invoiceRepo;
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
    customerRepo = LocalCustomerRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    settingsRepo = LocalSettingsRepository(db: db, auditLogService: auditSvc);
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
    invoiceRepo = LocalInvoiceRepository(db);

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Jaya',
      fullName: 'Owner',
      username: 'owner',
      password: 'password123',
      pin: '1234',
    );
    await userRepo.createUser(
      actor: owner,
      username: 'kasir',
      fullName: 'Kasir Satu',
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

  test('Invoice preserves store/payment/product snapshots and generates PDF',
      () async {
    await settingsRepo.updateSettings(
      actor: owner,
      settings: const StoreSettingsEntity(
        storeName: 'Toko Lama',
        address: 'Jl. Melati 1',
        phone: '0811111',
        email: 'lama@toko.id',
        receiptHeader: '',
        receiptFooter: 'Terima kasih',
        taxPercent: 0,
        allowNegativeStock: false,
        autoLockMinutes: 15,
        bankAccountInfo: '',
        bankName: 'BCA',
        bankAccountHolder: 'Toko Lama',
        bankAccountNumber: '111222333',
        qrisLabel: 'QRIS TOKO LAMA',
        qrisNote: 'Scan QRIS',
        autoBackupEnabled: false,
      ),
    );

    final cust = await customerRepo.create(
      actor: owner,
      code: 'C-01',
      name: 'Bapak Andi',
      phone: '08129999',
      address: 'Jl. Kenanga 5',
    );
    final prod = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'KP-1',
        name: 'Kopi Arabika',
        costPrice: 15000,
        sellPrice: 25000,
        stockQty: 20,
      ),
    );

    final shift = await shiftRepo.openShift(actor: owner, openingCash: 50000);
    final sale = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      customerId: cust.id,
      items: [
        CartItem(
          productId: prod.id,
          productName: prod.name,
          sku: prod.sku,
          sellPrice: 25000,
          costPrice: 15000,
          qty: 2,
          availableStock: 20,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.transfer, amount: 30000),
        PaymentEntry(method: PaymentMethod.qris, amount: 20000),
      ],
    );

    expect(sale.invoiceNumber, startsWith('INV/'));
    expect(sale.invoiceNumber, endsWith('/000001'));

    // Mutate store, payment settings, and product price AFTER sale
    await settingsRepo.updateSettings(
      actor: owner,
      settings: const StoreSettingsEntity(
        storeName: 'Toko Baru Berubah',
        address: 'Jl. Baru 99',
        phone: '0899999',
        receiptHeader: '',
        receiptFooter: 'Baru',
        taxPercent: 0,
        allowNegativeStock: false,
        autoLockMinutes: 15,
        bankAccountInfo: '',
        bankName: 'Mandiri',
        bankAccountHolder: 'Toko Baru',
        bankAccountNumber: '999888777',
        qrisLabel: 'QRIS BARU',
        autoBackupEnabled: false,
      ),
    );
    await productRepo.update(
      actor: owner,
      id: prod.id,
      input: const ProductInput(
        sku: 'KP-1',
        name: 'Kopi Robusta',
        costPrice: 20000,
        sellPrice: 40000,
        stockQty: 18,
      ),
    );

    // Historical invoice must still reflect Toko Lama, BCA, and Kopi Arabika @25000
    final invoice = await invoiceRepo.getInvoiceBySaleId(
      actor: owner,
      saleId: sale.id,
    );
    expect(invoice, isNotNull);
    expect(invoice!.store.storeName, 'Toko Lama');
    expect(invoice.paymentInfo.bankName, 'BCA');
    expect(invoice.paymentInfo.bankNumber, '111222333');
    expect(invoice.paymentInfo.qrisLabel, 'QRIS TOKO LAMA');
    expect(invoice.customer.name, 'Bapak Andi');
    expect(invoice.items.first.productName, 'Kopi Arabika');
    expect(invoice.items.first.sellPrice, 25000);
    expect(invoice.status, InvoiceStatus.paid);

    // Cashier cannot view owner's invoice
    final cashierView = await invoiceRepo.getInvoiceBySaleId(
      actor: cashier,
      saleId: sale.id,
    );
    expect(cashierView, isNull);

    // PDF generation succeeds
    final pdfBytes = await InvoicePdfService().buildPdfBytes(invoice);
    expect(pdfBytes.isNotEmpty, isTrue);

    // Partial return updates invoice status to returned_partial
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
          refundAmount: 25000,
        ),
      ],
      reason: 'Retur 1',
      refundMethod: 'cash',
    );
    final afterReturn = await invoiceRepo.getInvoiceBySaleId(
      actor: owner,
      saleId: sale.id,
    );
    expect(afterReturn?.status, InvoiceStatus.returnedPartial);
  });
}
