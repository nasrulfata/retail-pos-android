import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/categories/domain/entities/category_entity.dart';
import 'package:retail_pos/features/categories/domain/repositories/category_repository.dart';

class LocalCategoryRepository implements CategoryRepository {
  LocalCategoryRepository({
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
  Future<List<CategoryEntity>> getAll({bool activeOnly = false}) async {
    final query = _db.select(_db.categories)
      ..where((c) => c.deletedAt.isNull())
      ..orderBy([(c) => OrderingTerm.asc(c.name)]);
    if (activeOnly) {
      query.where((c) => c.isActive.equals(true));
    }
    final rows = await query.get();
    return rows.map(_mapRow).toList();
  }

  @override
  Future<CategoryEntity> create({
    required UserEntity actor,
    required String name,
    String description = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Nama kategori wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();

    await _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            id: id,
            name: cleanName,
            description: Value(description.trim()),
            createdAt: now,
            updatedAt: now,
            deviceId: Value(deviceId),
            sourceDeviceId: Value(deviceId),
          ),
        );

    await _auditLogService.log(
      userId: actor.id,
      action: 'CREATE_CATEGORY',
      entityType: 'categories',
      entityId: id,
      details: {'name': cleanName},
    );

    final row = await (_db.select(_db.categories)
          ..where((c) => c.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<CategoryEntity> update({
    required UserEntity actor,
    required String id,
    required String name,
    String description = '',
    bool isActive = true,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Nama kategori wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();
    final updated = await (_db.update(_db.categories)
          ..where((c) => c.id.equals(id) & c.deletedAt.isNull()))
        .write(
      CategoriesCompanion(
        name: Value(cleanName),
        description: Value(description.trim()),
        isActive: Value(isActive),
        updatedAt: Value(now),
      ),
    );

    if (updated == 0) {
      throw const NotFoundFailure('Kategori tidak ditemukan.');
    }

    await _auditLogService.log(
      userId: actor.id,
      action: 'UPDATE_CATEGORY',
      entityType: 'categories',
      entityId: id,
      details: {'name': cleanName, 'is_active': isActive},
    );

    final row = await (_db.select(_db.categories)
          ..where((c) => c.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> delete({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final now = DateTimeHelper.nowMillis();

    await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_CATEGORY',
      entityType: 'categories',
      entityId: id,
    );
  }

  CategoryEntity _mapRow(CategoryRow row) {
    return CategoryEntity(
      id: row.id,
      name: row.name,
      description: row.description,
      isActive: row.isActive,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
    );
  }
}
