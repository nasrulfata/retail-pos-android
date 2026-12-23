import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/password_hasher.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/users/domain/repositories/user_repository.dart';

class LocalUserRepository implements UserRepository {
  LocalUserRepository({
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
  Future<List<UserEntity>> getAllUsers(UserEntity actor) async {
    PermissionGuard.require(actor, PermissionCode.usersManage);

    final userRows = await (_db.select(_db.users)
          ..where((u) => u.deletedAt.isNull())
          ..orderBy([(u) => OrderingTerm.asc(u.fullName)]))
        .get();

    final rolesList = await _db.select(_db.roles).get();
    final roleById = {for (final r in rolesList) r.id: r};

    return userRows.map((u) {
      final role = roleById[u.roleId];
      return UserEntity(
        id: u.id,
        username: u.username,
        fullName: u.fullName,
        roleId: u.roleId,
        roleCode: role?.code ?? RoleCode.cashier,
        roleName: role?.name ?? 'Kasir',
        permissions: const {},
        isActive: u.isActive,
        hasPin: u.pinHash != null && u.pinHash!.isNotEmpty,
        lastLoginAt: u.lastLoginAt != null
            ? DateTime.fromMillisecondsSinceEpoch(u.lastLoginAt!)
            : null,
      );
    }).toList();
  }

  @override
  Future<List<RoleEntity>> getAllRoles(UserEntity actor) async {
    PermissionGuard.require(actor, PermissionCode.usersManage);
    final roleRows = await _db.select(_db.roles).get();
    return roleRows
        .map(
          (r) => RoleEntity(
            id: r.id,
            code: r.code,
            name: r.name,
            description: r.description,
            permissions: const {},
          ),
        )
        .toList();
  }

  @override
  Future<UserEntity> createUser({
    required UserEntity actor,
    required String username,
    required String fullName,
    required String roleId,
    required String password,
    String? pin,
  }) async {
    PermissionGuard.require(actor, PermissionCode.usersManage);

    final cleanUsername = username.trim().toLowerCase();
    if (cleanUsername.length < 3) {
      throw const ValidationFailure('Username minimal 3 karakter.');
    }
    if (fullName.trim().isEmpty) {
      throw const ValidationFailure('Nama lengkap wajib diisi.');
    }
    if (password.length < 6) {
      throw const ValidationFailure('Password minimal 6 karakter.');
    }
    if (pin != null &&
        pin.isNotEmpty &&
        !RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      throw const ValidationFailure('PIN harus 4-6 digit angka.');
    }

    final existing = await (_db.select(_db.users)
          ..where((u) => u.username.equals(cleanUsername)))
        .getSingleOrNull();
    if (existing != null) {
      throw const ValidationFailure('Username sudah digunakan.');
    }

    final roleRow = await (_db.select(_db.roles)
          ..where((r) => r.id.equals(roleId)))
        .getSingleOrNull();
    if (roleRow == null) {
      throw const NotFoundFailure('Role tidak ditemukan.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();

    await _db.into(_db.users).insert(
          UsersCompanion.insert(
            id: id,
            username: cleanUsername,
            fullName: fullName.trim(),
            roleId: roleId,
            passwordHash: PasswordHasher.hash(password),
            pinHash: Value(
              (pin != null && pin.isNotEmpty)
                  ? PasswordHasher.hash(pin)
                  : null,
            ),
            isActive: const Value(true),
            createdAt: now,
            updatedAt: now,
            deviceId: Value(deviceId),
            sourceDeviceId: Value(deviceId),
          ),
        );

    await _auditLogService.log(
      userId: actor.id,
      action: 'CREATE_USER',
      entityType: 'users',
      entityId: id,
      details: {'username': cleanUsername, 'role': roleRow.code},
    );

    return UserEntity(
      id: id,
      username: cleanUsername,
      fullName: fullName.trim(),
      roleId: roleRow.id,
      roleCode: roleRow.code,
      roleName: roleRow.name,
      permissions: const {},
      isActive: true,
      hasPin: pin != null && pin.isNotEmpty,
    );
  }

  @override
  Future<void> setUserActive({
    required UserEntity actor,
    required String targetUserId,
    required bool isActive,
  }) async {
    PermissionGuard.require(actor, PermissionCode.usersManage);
    if (actor.id == targetUserId && !isActive) {
      throw const ValidationFailure(
        'Anda tidak dapat menonaktifkan akun Anda sendiri.',
      );
    }

    await (_db.update(_db.users)..where((u) => u.id.equals(targetUserId)))
        .write(
      UsersCompanion(
        isActive: Value(isActive),
        updatedAt: Value(DateTimeHelper.nowMillis()),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: isActive ? 'ACTIVATE_USER' : 'DEACTIVATE_USER',
      entityType: 'users',
      entityId: targetUserId,
    );
  }
}
