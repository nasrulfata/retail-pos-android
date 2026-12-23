import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/units/domain/entities/unit_entity.dart';
import 'package:retail_pos/features/units/domain/repositories/unit_repository.dart';

class LocalUnitRepository implements UnitRepository {
  LocalUnitRepository({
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
  Future<List<UnitEntity>> getAll({bool activeOnly = false}) async {
    final query = _db.select(_db.units)
      ..where((u) => u.deletedAt.isNull())
      ..orderBy([(u) => OrderingTerm.asc(u.name)]);
    if (activeOnly) {
      query.where((u) => u.isActive.equals(true));
    }
    final rows = await query.get();
    return rows.map(_mapRow).toList();
  }

  @override
  Future<UnitEntity> create({
    required UserEntity actor,
    required String code,
    required String name,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();

    if (cleanCode.isEmpty) {
      throw const ValidationFailure('Kode satuan wajib diisi.');
    }
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Nama satuan wajib diisi.');
    }

    final existing = await (_db.select(_db.units)
          ..where((u) => u.code.equals(cleanCode) & u.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing != null) {
      throw const ValidationFailure('Kode satuan sudah digunakan.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();

    await _db.into(_db.units).insert(
          UnitsCompanion.insert(
            id: id,
            code: cleanCode,
            name: cleanName,
            createdAt: now,
            updatedAt: now,
            deviceId: Value(deviceId),
            sourceDeviceId: Value(deviceId),
          ),
        );

    await _auditLogService.log(
      userId: actor.id,
      action: 'CREATE_UNIT',
      entityType: 'units',
      entityId: id,
      details: {'code': cleanCode, 'name': cleanName},
    );

    final row =
        await (_db.select(_db.units)..where((u) => u.id.equals(id))).getSingle();
    return _mapRow(row);
  }

  @override
  Future<UnitEntity> update({
    required UserEntity actor,
    required String id,
    required String code,
    required String name,
    bool isActive = true,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();

    if (cleanCode.isEmpty || cleanName.isEmpty) {
      throw const ValidationFailure('Kode dan nama satuan wajib diisi.');
    }

    final duplicate = await (_db.select(_db.units)
          ..where(
            (u) =>
                u.code.equals(cleanCode) &
                u.id.isNotValue(id) &
                u.deletedAt.isNull(),
          ))
        .getSingleOrNull();
    if (duplicate != null) {
      throw const ValidationFailure('Kode satuan sudah digunakan.');
    }

    final now = DateTimeHelper.nowMillis();
    final updated = await (_db.update(_db.units)
          ..where((u) => u.id.equals(id) & u.deletedAt.isNull()))
        .write(
      UnitsCompanion(
        code: Value(cleanCode),
        name: Value(cleanName),
        isActive: Value(isActive),
        updatedAt: Value(now),
      ),
    );
    if (updated == 0) {
      throw const NotFoundFailure('Satuan tidak ditemukan.');
    }

    await _auditLogService.log(
      userId: actor.id,
      action: 'UPDATE_UNIT',
      entityType: 'units',
      entityId: id,
      details: {'code': cleanCode, 'name': cleanName},
    );

    final row =
        await (_db.select(_db.units)..where((u) => u.id.equals(id))).getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> delete({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final now = DateTimeHelper.nowMillis();

    await (_db.update(_db.units)..where((u) => u.id.equals(id))).write(
      UnitsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_UNIT',
      entityType: 'units',
      entityId: id,
    );
  }

  UnitEntity _mapRow(UnitRow row) {
    return UnitEntity(
      id: row.id,
      code: row.code,
      name: row.name,
      isActive: row.isActive,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
    );
  }
}
