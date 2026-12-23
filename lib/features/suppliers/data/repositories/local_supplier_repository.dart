import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/suppliers/domain/entities/supplier_entity.dart';
import 'package:retail_pos/features/suppliers/domain/repositories/supplier_repository.dart';

class LocalSupplierRepository implements SupplierRepository {
  LocalSupplierRepository({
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
  Future<List<SupplierEntity>> search({String query = ''}) async {
    final clean = query.trim().toLowerCase();
    final select = _db.select(_db.suppliers)
      ..where((s) => s.deletedAt.isNull())
      ..orderBy([(s) => OrderingTerm.asc(s.name)]);

    if (clean.isNotEmpty) {
      select.where(
        (s) =>
            s.name.lower().like('%$clean%') |
            s.code.lower().like('%$clean%') |
            s.phone.lower().like('%$clean%'),
      );
    }

    final rows = await select.get();
    return rows.map(_mapRow).toList();
  }

  @override
  Future<SupplierEntity> create({
    required UserEntity actor,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.suppliersManage);
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();
    if (cleanCode.isEmpty || cleanName.isEmpty) {
      throw const ValidationFailure('Kode dan nama supplier wajib diisi.');
    }

    final existing = await (_db.select(_db.suppliers)
          ..where((s) => s.code.equals(cleanCode) & s.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing != null) {
      throw ValidationFailure('Kode supplier "$cleanCode" sudah digunakan.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();

    await _db.into(_db.suppliers).insert(
          SuppliersCompanion.insert(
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
      action: 'CREATE_SUPPLIER',
      entityType: 'suppliers',
      entityId: id,
      details: {'code': cleanCode, 'name': cleanName},
    );

    final row = await (_db.select(_db.suppliers)
          ..where((s) => s.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<SupplierEntity> update({
    required UserEntity actor,
    required String id,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.suppliersManage);
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();
    if (cleanCode.isEmpty || cleanName.isEmpty) {
      throw const ValidationFailure('Kode dan nama supplier wajib diisi.');
    }

    final duplicate = await (_db.select(_db.suppliers)
          ..where(
            (s) =>
                s.code.equals(cleanCode) &
                s.id.isNotValue(id) &
                s.deletedAt.isNull(),
          ))
        .getSingleOrNull();
    if (duplicate != null) {
      throw ValidationFailure('Kode supplier "$cleanCode" sudah digunakan.');
    }

    final now = DateTimeHelper.nowMillis();
    final updated = await (_db.update(_db.suppliers)
          ..where((s) => s.id.equals(id) & s.deletedAt.isNull()))
        .write(
      SuppliersCompanion(
        code: Value(cleanCode),
        name: Value(cleanName),
        phone: Value(phone.trim()),
        address: Value(address.trim()),
        notes: Value(notes.trim()),
        updatedAt: Value(now),
      ),
    );
    if (updated == 0) {
      throw const NotFoundFailure('Supplier tidak ditemukan.');
    }

    await _auditLogService.log(
      userId: actor.id,
      action: 'UPDATE_SUPPLIER',
      entityType: 'suppliers',
      entityId: id,
    );

    final row = await (_db.select(_db.suppliers)
          ..where((s) => s.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> delete({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.suppliersManage);
    final now = DateTimeHelper.nowMillis();

    await (_db.update(_db.suppliers)..where((s) => s.id.equals(id))).write(
      SuppliersCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_SUPPLIER',
      entityType: 'suppliers',
      entityId: id,
    );
  }

  SupplierEntity _mapRow(SupplierRow row) {
    return SupplierEntity(
      id: row.id,
      code: row.code,
      name: row.name,
      phone: row.phone,
      address: row.address,
      notes: row.notes,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
    );
  }
}
