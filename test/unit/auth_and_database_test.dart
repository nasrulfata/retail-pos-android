import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/dashboard/data/repositories/local_dashboard_repository.dart';
import 'package:retail_pos/features/users/data/repositories/local_user_repository.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

class _InMemorySecureStorage extends SecureStorageService {
  final Map<String, String> _store = {};

  @override
  Future<String?> getDeviceId() async => _store['device_id'];

  @override
  Future<void> saveDeviceId(String deviceId) async =>
      _store['device_id'] = deviceId;

  @override
  Future<String?> getActiveSessionId() async => _store['session_id'];

  @override
  Future<void> saveActiveSessionId(String sessionId) async =>
      _store['session_id'] = sessionId;

  @override
  Future<void> clearActiveSessionId() async => _store.remove('session_id');
}

void main() {
  late AppDatabase db;
  late _InMemorySecureStorage secureStorage;
  late DeviceIdService deviceIdService;
  late AuditLogService auditLogService;
  late LocalAuthRepository authRepo;
  late LocalUserRepository userRepo;
  late LocalDashboardRepository dashboardRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    secureStorage = _InMemorySecureStorage();
    deviceIdService = DeviceIdService(secureStorage);
    auditLogService = AuditLogService(
      db: db,
      deviceIdService: deviceIdService,
    );
    authRepo = LocalAuthRepository(
      db: db,
      secureStorage: secureStorage,
      deviceIdService: deviceIdService,
      auditLogService: auditLogService,
    );
    userRepo = LocalUserRepository(
      db: db,
      deviceIdService: deviceIdService,
      auditLogService: auditLogService,
    );
    dashboardRepo = LocalDashboardRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('initializes schema, seeds roles & permissions, and sets up owner',
      () async {
    expect(await authRepo.hasAnyUser(), isFalse);

    final owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Berkah',
      fullName: 'Budi Santoso',
      username: 'owner',
      password: 'password123',
      pin: '123456',
    );

    expect(await authRepo.hasAnyUser(), isTrue);
    expect(owner.roleCode, 'OWNER');
    expect(owner.permissions, isNotEmpty);

    // Restores session
    final restored = await authRepo.restoreActiveSession();
    expect(restored?.id, owner.id);

    // Login with PIN
    final pinLogin = await authRepo.loginWithPin(
      username: 'owner',
      pin: '123456',
    );
    expect(pinLogin.id, owner.id);

    // Wrong password throws AuthenticationFailure
    expect(
      () => authRepo.loginWithPassword(username: 'owner', password: 'wrong'),
      throwsA(isA<AuthenticationFailure>()),
    );
  });

  test('RBAC enforces user creation and prevents self-deactivation', () async {
    final owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Maju',
      fullName: 'Owner',
      username: 'owner',
      password: 'password123',
      pin: '1234',
    );

    final cashier = await userRepo.createUser(
      actor: owner,
      username: 'kasir1',
      fullName: 'Kasir Satu',
      roleId: 'role-cashier',
      password: 'kasirpassword',
      pin: '4321',
    );

    expect(cashier.roleCode, 'CASHIER');

    // Owner cannot deactivate themselves
    expect(
      () => userRepo.setUserActive(
        actor: owner,
        targetUserId: owner.id,
        isActive: false,
      ),
      throwsA(isA<ValidationFailure>()),
    );

    // Cashier cannot list or create users (RBAC in business logic)
    final loggedInCashier = await authRepo.loginWithPassword(
      username: 'kasir1',
      password: 'kasirpassword',
    );
    expect(
      () => userRepo.getAllUsers(loggedInCashier),
      throwsA(isA<PermissionDeniedFailure>()),
    );
  });

  test('Dashboard aggregates real SQLite sales, profit, and stock', () async {
    final owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Uji',
      fullName: 'Owner',
      username: 'owner',
      password: 'password123',
      pin: '1234',
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.products).insert(
          ProductsCompanion.insert(
            id: 'prod-1',
            sku: 'SKU-001',
            name: 'Beras 5kg',
            costPrice: const Value(60000),
            sellPrice: const Value(75000),
            stockQty: const Value(2),
            minStock: const Value(5),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.sales).insert(
          SalesCompanion.insert(
            id: 'sale-1',
            invoiceNumber: 'INV-001',
            cashierId: owner.id,
            status: 'completed',
            subtotal: const Value(150000),
            totalAmount: const Value(150000),
            paidAmount: const Value(150000),
            completedAt: Value(now),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.saleItems).insert(
          SaleItemsCompanion.insert(
            id: 'si-1',
            saleId: 'sale-1',
            productId: 'prod-1',
            productName: 'Beras 5kg',
            sku: 'SKU-001',
            sellPrice: 75000,
            costPrice: 60000,
            qty: 2,
            lineTotal: 150000,
          ),
        );

    final summary = await dashboardRepo.getSummary(
      DateRangeFilter.fromPreset(DateFilterPreset.today),
    );

    expect(summary.totalRevenue, 150000);
    expect(summary.transactionCount, 1);
    expect(summary.grossProfit, 30000);
    expect(summary.totalItemsSold, 2);
    expect(summary.lowStockCount, 1);
    expect(summary.topProducts.first.productName, 'Beras 5kg');
  });
}
