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
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/pos/data/repositories/local_pos_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';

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
  late LocalProductRepository productRepo;
  late LocalCashShiftRepository shiftRepo;
  late LocalPosRepository posRepo;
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

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko POS',
      fullName: 'Owner',
      username: 'owner',
      password: 'password123',
      pin: '1234',
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('PosTotals calculates subtotal, discounts, tax, fee, and change', () {
    const items = [
      CartItem(
        productId: 'p1',
        productName: 'Kopi',
        sku: 'KP-1',
        sellPrice: 10000,
        costPrice: 6000,
        qty: 2,
        discountAmount: 1000,
        availableStock: 10,
      ),
      CartItem(
        productId: 'p2',
        productName: 'Roti',
        sku: 'RT-1',
        sellPrice: 15000,
        costPrice: 9000,
        qty: 1,
        availableStock: 5,
      ),
    ];

    final totals = PosTotals.calculate(
      items: items,
      transactionDiscount: 2000,
      taxAmount: 1000,
      extraFee: 500,
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 20000),
        PaymentEntry(method: PaymentMethod.qris, amount: 20000),
      ],
    );

    expect(totals.subtotal, 35000);
    expect(totals.itemDiscounts, 1000);
    expect(totals.transactionDiscount, 2000);
    expect(totals.grandTotal, 33500);
    expect(totals.totalPaid, 40000);
    expect(totals.changeAmount, 6500);
  });

  test('Shift open, cash in/out, expected cash formula, and close shift',
      () async {
    final shift = await shiftRepo.openShift(
      actor: owner,
      openingCash: 100000,
    );
    expect(shift.isOpen, isTrue);

    // Cannot open second shift while one is open
    expect(
      () => shiftRepo.openShift(actor: owner, openingCash: 50000),
      throwsA(isA<ValidationFailure>()),
    );

    await shiftRepo.addCashTransaction(
      actor: owner,
      shiftId: shift.id,
      type: 'cash_in',
      amount: 50000,
      description: 'Tambah kembalian',
    );
    await shiftRepo.addCashTransaction(
      actor: owner,
      shiftId: shift.id,
      type: 'cash_out',
      amount: 20000,
      description: 'Beli plastik',
    );

    final expected = ShiftSummaryEntity.calculateExpectedCash(
      openingCash: 100000,
      cashSalesTotal: 0,
      cashInTotal: 50000,
      cashOutTotal: 20000,
      cashRefundTotal: 0,
    );
    expect(expected, 130000);

    final closed = await shiftRepo.closeShift(
      actor: owner,
      shiftId: shift.id,
      actualCash: 125000,
    );
    expect(closed.isOpen, isFalse);
    expect(closed.expectedCash, 130000);
    expect(closed.differenceCash, -5000);

    // Closed shift cannot accept new cash transactions
    expect(
      () => shiftRepo.addCashTransaction(
        actor: owner,
        shiftId: shift.id,
        type: 'cash_in',
        amount: 1000,
        description: 'Terlambat',
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('Atomic POS checkout deducts stock, logs movement, and keeps snapshot',
      () async {
    final shift = await shiftRepo.openShift(actor: owner, openingCash: 100000);
    final product = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'BRS-5',
        barcode: '8991111',
        name: 'Beras 5kg',
        costPrice: 60000,
        sellPrice: 75000,
        stockQty: 10,
      ),
    );

    final cartItem = CartItem(
      productId: product.id,
      productName: product.name,
      sku: product.sku,
      barcode: product.barcode,
      sellPrice: product.sellPrice,
      costPrice: product.costPrice,
      qty: 2,
      availableStock: product.stockQty,
    );

    // Reject insufficient payment
    expect(
      () => posRepo.checkout(
        actor: owner,
        shiftId: shift.id,
        items: [cartItem],
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 100000),
        ],
      ),
      throwsA(isA<ValidationFailure>()),
    );

    // Reject stock exceeding available qty (rollback guarantees stock stays 10)
    expect(
      () => posRepo.checkout(
        actor: owner,
        shiftId: shift.id,
        items: [cartItem.copyWith(qty: 99)],
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 10000000),
        ],
      ),
      throwsA(isA<ValidationFailure>()),
    );
    expect((await productRepo.getById(product.id))?.stockQty, 10);

    // Valid split payment checkout
    final sale = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      items: [cartItem],
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 100000),
        PaymentEntry(method: PaymentMethod.qris, amount: 50000),
      ],
    );

    expect(sale.status, 'completed');
    expect(sale.totalAmount, 150000);
    expect(sale.paidAmount, 150000);
    expect(sale.changeAmount, 0);

    // Stock deducted to 8
    expect((await productRepo.getById(product.id))?.stockQty, 8);

    // Stock movement recorded
    final movements = await db.select(db.stockMovements).get();
    expect(movements.length, 1);
    expect(movements.first.qtyChange, -2);
    expect(movements.first.stockBefore, 10);
    expect(movements.first.stockAfter, 8);

    // Update master product price -> historical sale snapshot must remain 75000
    await productRepo.update(
      actor: owner,
      id: product.id,
      input: const ProductInput(
        sku: 'BRS-5',
        barcode: '8991111',
        name: 'Beras 5kg Baru',
        costPrice: 65000,
        sellPrice: 82000,
        stockQty: 8,
      ),
    );

    final historicalSale = await posRepo.getSaleById(sale.id);
    expect(historicalSale?.items.first.productName, 'Beras 5kg');
    expect(historicalSale?.items.first.sellPrice, 75000);

    // Shift summary reflects 100000 cash & 50000 non-cash
    final shiftSummary = await shiftRepo.getShiftSummary(shift.id);
    expect(shiftSummary.cashSalesTotal, 100000);
    expect(shiftSummary.nonCashSalesTotal, 50000);
    expect(shiftSummary.expectedCash, 200000);
  });

  test('Hold and Resume transaction completes cleanly', () async {
    final shift = await shiftRepo.openShift(actor: owner, openingCash: 50000);
    final product = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'MNY-1',
        name: 'Minyak 1L',
        costPrice: 14000,
        sellPrice: 18000,
        stockQty: 5,
      ),
    );

    final held = await posRepo.saveHeldOrDraft(
      actor: owner,
      shiftId: shift.id,
      items: [
        CartItem(
          productId: product.id,
          productName: product.name,
          sku: product.sku,
          sellPrice: product.sellPrice,
          costPrice: product.costPrice,
          qty: 1,
          availableStock: 5,
        ),
      ],
      status: 'held',
    );

    expect((await posRepo.getHeldAndDraftSales()).length, 1);

    final completed = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      items: held.items,
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 20000),
      ],
      resumeSaleId: held.id,
    );

    expect(completed.status, 'completed');
    expect(completed.changeAmount, 2000);
    expect((await posRepo.getHeldAndDraftSales()), isEmpty);
  });
}
