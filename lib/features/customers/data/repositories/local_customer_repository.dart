import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/customers/domain/entities/customer_entity.dart';
import 'package:retail_pos/features/customers/domain/repositories/customer_repository.dart';

class LocalCustomerRepository implements CustomerRepository {
  LocalCustomerRepository({
    required AppDatabase db,
    required DeviceIdService deviceIdService,
    required AuditLogService auditLogService,
  })  : _db = db,
        _deviceIdService = deviceIdService,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final DeviceIdService _deviceIdService;
  final AuditLogService _auditLogService;

  @override
  Future<List<CustomerEntity>> search({String query = ''}) async {
    final clean = query.trim().toLowerCase();
    final select = _db.select(_db.customers)
      ..where((c) => c.deletedAt.isNull())
      ..orderBy([
        (c) => OrderingTerm.desc(c.isGeneral),
        (c) => OrderingTerm.asc(c.name),
      ]);

    if (clean.isNotEmpty) {
      select.where(
        (c) =>
            c.name.lower().like('%$clean%') |
            c.code.lower().like('%$clean%') |
            c.phone.lower().like('%$clean%'),
      );
    }

    final rows = await select.get();
    final salesRows = await (_db.select(_db.sales)
          ..where((s) => s.status.equals('completed') & s.deletedAt.isNull()))
        .get();

    final countMap = <String, int>{};
    final spentMap = <String, int>{};
    for (final s in salesRows) {
      final cid = s.customerId;
      if (cid != null) {
        countMap[cid] = (countMap[cid] ?? 0) + 1;
        spentMap[cid] = (spentMap[cid] ?? 0) + s.totalAmount;
      }
    }

    return rows
        .map(
          (r) => CustomerEntity(
            id: r.id,
            code: r.code,
            name: r.name,
            phone: r.phone,
            address: r.address,
            notes: r.notes,
            isGeneral: r.isGeneral,
            transactionCount: countMap[r.id] ?? 0,
            totalSpent: spentMap[r.id] ?? 0,
            createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
          ),
        )
        .toList();
  }

  @override
  Future<CustomerEntity> create({
    required UserEntity actor,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.customersManage);
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();
    if (cleanCode.isEmpty || cleanName.isEmpty) {
      throw const ValidationFailure('Kode dan nama pelanggan wajib diisi.');
    }

    final existing = await (_db.select(_db.customers)
          ..where((c) => c.code.equals(cleanCode) & c.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing != null) {
      throw ValidationFailure('Kode pelanggan "$cleanCode" sudah digunakan.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();

    await _db.into(_db.customers).insert(
          CustomersCompanion.insert(
            id: id,
            code: cleanCode,
            name: cleanName,
            phone: Value(phone.trim()),
            address: Value(address.trim()),
            notes: Value(notes.trim()),
            createdAt: now,
            updatedAt: now,
            deviceId: Value(deviceId),
            sourceDeviceId: Value(deviceId),
          ),
        );

    await _auditLogService.log(
      userId: actor.id,
      action: 'CREATE_CUSTOMER',
      entityType: 'customers',
      entityId: id,
      details: {'code': cleanCode, 'name': cleanName},
    );

    return (await search()).firstWhere((c) => c.id == id);
  }

  @override
  Future<CustomerEntity> update({
    required UserEntity actor,
    required String id,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.customersManage);
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();
    if (cleanCode.isEmpty || cleanName.isEmpty) {
      throw const ValidationFailure('Kode dan nama pelanggan wajib diisi.');
    }

    final duplicate = await (_db.select(_db.customers)
          ..where(
            (c) =>
                c.code.equals(cleanCode) &
                c.id.isNotValue(id) &
                c.deletedAt.isNull(),
          ))
        .getSingleOrNull();
    if (duplicate != null) {
      throw ValidationFailure('Kode pelanggan "$cleanCode" sudah digunakan.');
    }

    final now = DateTimeHelper.nowMillis();
    final updated = await (_db.update(_db.customers)
          ..where((c) => c.id.equals(id) & c.deletedAt.isNull()))
        .write(
      CustomersCompanion(
        code: Value(cleanCode),
        name: Value(cleanName),
        phone: Value(phone.trim()),
        address: Value(address.trim()),
        notes: Value(notes.trim()),
        updatedAt: Value(now),
      ),
    );
    if (updated == 0) {
      throw const NotFoundFailure('Pelanggan tidak ditemukan.');
    }

    await _auditLogService.log(
      userId: actor.id,
      action: 'UPDATE_CUSTOMER',
      entityType: 'customers',
      entityId: id,
    );

    return (await search()).firstWhere((c) => c.id == id);
  }

  @override
  Future<void> delete({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.customersManage);
    final row = await (_db.select(_db.customers)
          ..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw const NotFoundFailure('Pelanggan tidak ditemukan.');
    }
    if (row.isGeneral) {
      throw const ValidationFailure('Pelanggan Umum default tidak dapat dihapus.');
    }

    final now = DateTimeHelper.nowMillis();
    await (_db.update(_db.customers)..where((c) => c.id.equals(id))).write(
      CustomersCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_CUSTOMER',
      entityType: 'customers',
      entityId: id,
    );
  }
}
