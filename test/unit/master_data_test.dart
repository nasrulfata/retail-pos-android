import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/categories/data/repositories/local_category_repository.dart';
import 'package:retail_pos/features/customers/data/repositories/local_customer_repository.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/products/infrastructure/product_import_export_service.dart';
import 'package:retail_pos/features/suppliers/data/repositories/local_supplier_repository.dart';
import 'package:retail_pos/features/units/data/repositories/local_unit_repository.dart';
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
  late LocalCategoryRepository categoryRepo;
  late LocalUnitRepository unitRepo;
  late LocalProductRepository productRepo;
  late LocalCustomerRepository customerRepo;
  late LocalSupplierRepository supplierRepo;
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
    categoryRepo = LocalCategoryRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );
    unitRepo = LocalUnitRepository(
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
    supplierRepo = LocalSupplierRepository(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
    );

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Master',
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

  test('Categories and Units CRUD enforces unique codes and RBAC', () async {
    final cat = await categoryRepo.create(actor: owner, name: 'Sembako');
    final unit =
        await unitRepo.create(actor: owner, code: 'pcs', name: 'Pieces');

    expect(cat.name, 'Sembako');
    expect(unit.code, 'PCS');

    expect(
      () => unitRepo.create(actor: owner, code: 'PCS', name: 'Duplicate'),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => categoryRepo.create(actor: cashier, name: 'Ditolak'),
      throwsA(isA<PermissionDeniedFailure>()),
    );
  });

  test('Products CRUD validates unique SKU/barcode, multi-barcode, and variants',
      () async {
    final cat = await categoryRepo.create(actor: owner, name: 'Minuman');
    final unit =
        await unitRepo.create(actor: owner, code: 'BTL', name: 'Botol');

    final product = await productRepo.create(
      actor: owner,
      input: ProductInput(
        sku: 'MNM-001',
        barcode: '8991234567890',
        name: 'Teh Botol',
        categoryId: cat.id,
        unitId: unit.id,
        costPrice: 3000,
        sellPrice: 5000,
        wholesalePrice: 4500,
        stockQty: 50,
        minStock: 10,
        extraBarcodes: const ['8991234567891'],
        variants: const [
          ProductVariantInput(
            sku: 'MNM-001-350',
            name: '350ml',
            costPrice: 2800,
            sellPrice: 4500,
            stockQty: 20,
          ),
        ],
      ),
    );

    expect(product.hasVariants, isTrue);
    expect(product.variants.length, 1);
    expect(product.extraBarcodes.length, 2);

    // Find by primary and extra barcode
    expect((await productRepo.findByBarcode('8991234567890'))?.id, product.id);
    expect((await productRepo.findByBarcode('8991234567891'))?.id, product.id);

    // Duplicate SKU rejected
    expect(
      () => productRepo.create(
        actor: owner,
        input: const ProductInput(
          sku: 'MNM-001',
          name: 'Produk Duplikat',
          costPrice: 1000,
          sellPrice: 2000,
        ),
      ),
      throwsA(isA<ValidationFailure>()),
    );

    // Duplicate barcode rejected
    expect(
      () => productRepo.create(
        actor: owner,
        input: const ProductInput(
          sku: 'MNM-002',
          barcode: '8991234567891',
          name: 'Produk Barcode Duplikat',
          costPrice: 1000,
          sellPrice: 2000,
        ),
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('CSV parse and Excel export/import roundtrip works offline', () async {
    final svc = ProductImportExportService();
    const csvData =
        'SKU,Barcode,Nama Produk,Harga Modal,Harga Jual,Harga Grosir,Stok,Stok Minimum,Deskripsi\n'
        'CSV-01,8990001,Gula Pasir 1kg,14000,17000,16500,25,5,Gula putih\n';

    final parsedCsv =
        svc.parseCsvBytes(Uint8List.fromList(utf8.encode(csvData)));
    expect(parsedCsv.length, 1);
    expect(parsedCsv.first.sku, 'CSV-01');
    expect(parsedCsv.first.sellPrice, 17000);

    await productRepo.importProducts(actor: owner, items: parsedCsv);
    final exportedList = await productRepo.getAllForExport();
    expect(exportedList.length, 1);

    final xlsxBytes = svc.exportToExcelBytes(exportedList);
    final reparsedXlsx = svc.parseExcelBytes(xlsxBytes);
    expect(reparsedXlsx.length, 1);
    expect(reparsedXlsx.first.name, 'Gula Pasir 1kg');
  });

  test('Customers protects Pelanggan Umum and Suppliers CRUD works', () async {
    final customers = await customerRepo.search();
    expect(customers.any((c) => c.isGeneral), isTrue);
    final general = customers.firstWhere((c) => c.isGeneral);

    expect(
      () => customerRepo.delete(actor: owner, id: general.id),
      throwsA(isA<ValidationFailure>()),
    );

    final cust = await customerRepo.create(
      actor: owner,
      code: 'C001',
      name: 'Ibu Ani',
      phone: '08123456789',
    );
    expect(cust.name, 'Ibu Ani');

    final sup = await supplierRepo.create(
      actor: owner,
      code: 'S001',
      name: 'PT Sumber Makmur',
    );
    expect(sup.code, 'S001');
  });
}
