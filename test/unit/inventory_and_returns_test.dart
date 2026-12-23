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
import 'package:retail_pos/features/inventory/data/repositories/local_inventory_repository.dart';
import 'package:retail_pos/features/inventory/domain/entities/inventory_entities.dart';
import 'package:retail_pos/features/pos/data/repositories/local_pos_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/purchases/data/repositories/local_purchase_repository.dart';
import 'package:retail_pos/features/purchases/domain/entities/purchase_entities.dart';
import 'package:retail_pos/features/returns/data/repositories/local_return_repository.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/suppliers/data/repositories/local_supplier_repository.dart';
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
  late LocalSupplierRepository supplierRepo;
  late LocalPurchaseRepository purchaseRepo;
  late LocalInventoryRepository inventoryRepo;
  late LocalCashShiftRepository shiftRepo;
  late LocalPosRepository posRepo;
  late LocalReturnRepository returnRepo;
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
    supplierRepo = LocalSupplierRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    purchaseRepo = LocalPurchaseRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    inventoryRepo = LocalInventoryRepository(
      db: db,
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

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Inventory',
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

  test('Purchase updates stock and calculates Moving Weighted Average HPP',
      () async {
    final sup = await supplierRepo.create(
      actor: owner,
      code: 'SUP-1',
      name: 'PT Maju',
    );
    final prod = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'GL-1',
        name: 'Gula 1kg',
        costPrice: 10000,
        sellPrice: 15000,
        stockQty: 10,
      ),
    );

    // 10 * 10000 + 10 * 12000 = 220000 / 20 = 11000
    final purchase = await purchaseRepo.createPurchase(
      actor: owner,
      supplierId: sup.id,
      items: [
        PurchaseItemInput(
          productId: prod.id,
          productName: prod.name,
          sku: prod.sku,
          qty: 10,
          buyPrice: 12000,
        ),
      ],
      paidAmount: 120000,
    );

    expect(purchase.status, 'paid');
    final updated = await productRepo.getById(prod.id);
    expect(updated?.stockQty, 20);
    expect(updated?.costPrice, 11000);

    final movements = await inventoryRepo.getMovements(productId: prod.id);
    expect(movements.first.movementType, 'purchase');
    expect(movements.first.qtyChange, 10);
  });

  test('Stock adjustment and Stock Opname record movements and block negative',
      () async {
    final prod = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'KP-1',
        name: 'Kopi',
        costPrice: 5000,
        sellPrice: 8000,
        stockQty: 10,
      ),
    );

    await inventoryRepo.adjustStock(
      actor: owner,
      productId: prod.id,
      qtyChange: -2,
      notes: 'Kemasan sobek',
    );
    expect((await productRepo.getById(prod.id))?.stockQty, 8);

    // Cannot adjust below 0
    expect(
      () => inventoryRepo.adjustStock(
        actor: owner,
        productId: prod.id,
        qtyChange: -20,
        notes: 'Invalid',
      ),
      throwsA(isA<ValidationFailure>()),
    );

    // Stock opname corrects physical count from 8 to 6
    final opname = await inventoryRepo.createOpname(
      actor: owner,
      items: [
        StockOpnameItemInput(
          productId: prod.id,
          productName: prod.name,
          systemQty: 8,
          physicalQty: 6,
        ),
      ],
    );
    expect(opname.itemsCount, 1);
    expect((await productRepo.getById(prod.id))?.stockQty, 6);
  });

  test('Sales return prevents over-return and restocks only good condition',
      () async {
    final shift = await shiftRepo.openShift(actor: owner, openingCash: 100000);
    final prod = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'MNM-1',
        name: 'Air Mineral',
        costPrice: 2000,
        sellPrice: 4000,
        stockQty: 10,
      ),
    );

    final sale = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      items: [
        CartItem(
          productId: prod.id,
          productName: prod.name,
          sku: prod.sku,
          sellPrice: 4000,
          costPrice: 2000,
          qty: 3,
          availableStock: 10,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 12000),
      ],
    );
    expect((await productRepo.getById(prod.id))?.stockQty, 7);

    final returnable = await returnRepo.getReturnableItemsForSale(sale.id);
    expect(returnable.first.remainingQty, 3);

    // Return 1 good (restocks to 8) + 1 damaged (does not restock)
    await returnRepo.createReturn(
      actor: owner,
      saleId: sale.id,
      items: [
        ReturnItemInput(
          saleItemId: returnable.first.saleItemId,
          productId: prod.id,
          qty: 1,
          condition: 'good',
          refundAmount: 4000,
        ),
      ],
      reason: 'Salah beli',
      refundMethod: 'cash',
    );
    expect((await productRepo.getById(prod.id))?.stockQty, 8);

    await returnRepo.createReturn(
      actor: owner,
      saleId: sale.id,
      items: [
        ReturnItemInput(
          saleItemId: returnable.first.saleItemId,
          productId: prod.id,
          qty: 1,
          condition: 'damaged',
          refundAmount: 4000,
        ),
      ],
      reason: 'Botol bocor',
      refundMethod: 'cash',
    );
    expect((await productRepo.getById(prod.id))?.stockQty, 8);

    // Remaining returnable is 1; trying to return 2 must fail
    expect(
      () => returnRepo.createReturn(
        actor: owner,
        saleId: sale.id,
        items: [
          ReturnItemInput(
            saleItemId: returnable.first.saleItemId,
            productId: prod.id,
            qty: 2,
            condition: 'good',
            refundAmount: 8000,
          ),
        ],
        reason: 'Over return',
        refundMethod: 'cash',
      ),
      throwsA(isA<ValidationFailure>()),
    );

    // Shift summary reflects 8000 cash refunds
    final summary = await shiftRepo.getShiftSummary(shift.id);
    expect(summary.cashRefundTotal, 8000);
    expect(summary.expectedCash, 100000 + 12000 - 8000);
  });

  test('Void sale enforces RBAC and reverses stock atomically', () async {
    final shift = await shiftRepo.openShift(actor: owner, openingCash: 50000);
    final prod = await productRepo.create(
      actor: owner,
      input: const ProductInput(
        sku: 'SNK-1',
        name: 'Keripik',
        costPrice: 5000,
        sellPrice: 10000,
        stockQty: 10,
      ),
    );

    final sale = await posRepo.checkout(
      actor: owner,
      shiftId: shift.id,
      items: [
        CartItem(
          productId: prod.id,
          productName: prod.name,
          sku: prod.sku,
          sellPrice: 10000,
          costPrice: 5000,
          qty: 2,
          availableStock: 10,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 20000),
      ],
    );
    expect((await productRepo.getById(prod.id))?.stockQty, 8);

    // Cashier cannot void
    expect(
      () => returnRepo.voidSale(
        actor: cashier,
        saleId: sale.id,
        reason: 'Tidak berhak',
      ),
      throwsA(isA<PermissionDeniedFailure>()),
    );

    // Owner voids sale -> stock returns to 10 & status is voided
    await returnRepo.voidSale(
      actor: owner,
      saleId: sale.id,
      reason: 'Salah input kasir',
    );
    expect((await productRepo.getById(prod.id))?.stockQty, 10);
    expect((await posRepo.getSaleById(sale.id))?.status, 'voided');
  });
}
