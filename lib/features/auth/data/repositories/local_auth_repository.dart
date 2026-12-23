import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/password_hasher.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/domain/repositories/auth_repository.dart';

class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository({
    required AppDatabase db,
    required SecureStorageService secureStorage,
    required DeviceIdService deviceIdService,
    required AuditLogService auditLogService,
  })  : _db = db,
        _secureStorage = secureStorage,
        _deviceIdService = deviceIdService,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final SecureStorageService _secureStorage;
  final DeviceIdService _deviceIdService;
  final AuditLogService _auditLogService;

  @override
  Future<bool> hasAnyUser() async {
    final countExp = _db.users.id.count();
    final query = _db.selectOnly(_db.users)
      ..addColumns([countExp])
      ..where(_db.users.deletedAt.isNull());
    final row = await query.getSingle();
    return (row.read(countExp) ?? 0) > 0;
  }

  @override
  Future<UserEntity> setupInitialOwner({
    required String storeName,
    required String fullName,
    required String username,
    required String password,
    required String pin,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    if (cleanUsername.length < 3) {
      throw const ValidationFailure('Username minimal 3 karakter.');
    }
    if (password.length < 6) {
      throw const ValidationFailure('Password minimal 6 karakter.');
    }
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      throw const ValidationFailure(
        'PIN harus berupa 4 hingga 6 digit angka.',
      );
    }

    final alreadyHasUser = await hasAnyUser();
    if (alreadyHasUser) {
      throw const ValidationFailure('Setup awal sudah pernah dilakukan.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final userId = AppUuid.generate();

    final ownerRole = await (_db.select(_db.roles)
          ..where((r) => r.code.equals(RoleCode.owner)))
        .getSingle();

    await _db.transaction(() async {
      await (_db.update(_db.storeSettings)
            ..where((s) => s.id.equals(AppConstants.defaultStoreId)))
          .write(
        StoreSettingsCompanion(
          storeName: Value(storeName.trim()),
          updatedAt: Value(now),
        ),
      );

      await _db.into(_db.users).insert(
            UsersCompanion.insert(
              id: userId,
              username: cleanUsername,
              fullName: fullName.trim(),
              roleId: ownerRole.id,
              passwordHash: PasswordHasher.hash(password),
              pinHash: Value(PasswordHasher.hash(pin)),
              isActive: const Value(true),
              lastLoginAt: Value(now),
              createdAt: now,
              updatedAt: now,
              deviceId: Value(deviceId),
              sourceDeviceId: Value(deviceId),
            ),
          );

      await _createSession(
        userId: userId,
        deviceId: deviceId,
        loginMethod: 'setup',
      );
    });

    await _auditLogService.log(
      userId: userId,
      action: 'SETUP_OWNER',
      entityType: 'users',
      entityId: userId,
      details: {'username': cleanUsername, 'store_name': storeName.trim()},
    );

    return _buildUserEntity(userId);
  }

  @override
  Future<UserEntity> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final userRow = await (_db.select(_db.users)
          ..where(
            (u) => u.username.equals(cleanUsername) & u.deletedAt.isNull(),
          ))
        .getSingleOrNull();

    if (userRow == null ||
        !PasswordHasher.verify(password, userRow.passwordHash)) {
      throw const AuthenticationFailure('Username atau password salah.');
    }
    if (!userRow.isActive) {
      throw const AuthenticationFailure(
        'Akun Anda nonaktif. Hubungi Owner/Admin.',
      );
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();

    await _db.transaction(() async {
      await (_db.update(_db.users)..where((u) => u.id.equals(userRow.id)))
          .write(UsersCompanion(lastLoginAt: Value(now)));
      await _createSession(
        userId: userRow.id,
        deviceId: deviceId,
        loginMethod: 'password',
      );
    });

    await _auditLogService.log(
      userId: userRow.id,
      action: 'LOGIN_PASSWORD',
      entityType: 'users',
      entityId: userRow.id,
    );

    return _buildUserEntity(userRow.id);
  }

  @override
  Future<UserEntity> loginWithPin({
    required String username,
    required String pin,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final userRow = await (_db.select(_db.users)
          ..where(
            (u) => u.username.equals(cleanUsername) & u.deletedAt.isNull(),
          ))
        .getSingleOrNull();

    if (userRow == null ||
        userRow.pinHash == null ||
        !PasswordHasher.verify(pin, userRow.pinHash!)) {
      throw const AuthenticationFailure('Username atau PIN salah.');
    }
    if (!userRow.isActive) {
      throw const AuthenticationFailure(
        'Akun Anda nonaktif. Hubungi Owner/Admin.',
      );
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();

    await _db.transaction(() async {
      await (_db.update(_db.users)..where((u) => u.id.equals(userRow.id)))
          .write(UsersCompanion(lastLoginAt: Value(now)));
      await _createSession(
        userId: userRow.id,
        deviceId: deviceId,
        loginMethod: 'pin',
      );
    });

    await _auditLogService.log(
      userId: userRow.id,
      action: 'LOGIN_PIN',
      entityType: 'users',
      entityId: userRow.id,
    );

    return _buildUserEntity(userRow.id);
  }

  @override
  Future<UserEntity?> restoreActiveSession() async {
    String? sessionId;
    try {
      sessionId = await _secureStorage.getActiveSessionId();
    } catch (_) {
      return null;
    }
    if (sessionId == null || sessionId.isEmpty) return null;

    final session = await (_db.select(_db.userSessions)
          ..where((s) => s.id.equals(sessionId!) & s.isActive.equals(true)))
        .getSingleOrNull();

    if (session == null) return null;

    final userRow = await (_db.select(_db.users)
          ..where((u) => u.id.equals(session.userId) & u.deletedAt.isNull()))
        .getSingleOrNull();
    if (userRow == null || !userRow.isActive) return null;

    return _buildUserEntity(userRow.id);
  }

  @override
  Future<void> lockActiveSession() async {
    try {
      final sessionId = await _secureStorage.getActiveSessionId();
      if (sessionId != null) {
        await (_db.update(_db.userSessions)
              ..where((s) => s.id.equals(sessionId)))
            .write(const UserSessionsCompanion(isLocked: Value(true)));
      }
    } catch (_) {
      // Ignore secure storage error in headless/test environments
    }
  }

  @override
  Future<UserEntity> unlockWithPin({
    required String userId,
    required String pin,
  }) async {
    final userRow = await (_db.select(_db.users)
          ..where((u) => u.id.equals(userId) & u.deletedAt.isNull()))
        .getSingleOrNull();

    if (userRow == null || !userRow.isActive) {
      throw const AuthenticationFailure('Pengguna tidak valid.');
    }
    if (userRow.pinHash == null ||
        !PasswordHasher.verify(pin, userRow.pinHash!)) {
      throw const AuthenticationFailure('PIN salah.');
    }

    try {
      final sessionId = await _secureStorage.getActiveSessionId();
      if (sessionId != null) {
        await (_db.update(_db.userSessions)
              ..where((s) => s.id.equals(sessionId)))
            .write(const UserSessionsCompanion(isLocked: Value(false)));
      }
    } catch (_) {}

    await _auditLogService.log(
      userId: userId,
      action: 'UNLOCK_PIN',
      entityType: 'users',
      entityId: userId,
    );

    return _buildUserEntity(userId);
  }

  @override
  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw const ValidationFailure('Password baru minimal 6 karakter.');
    }
    final userRow = await (_db.select(_db.users)
          ..where((u) => u.id.equals(userId) & u.deletedAt.isNull()))
        .getSingleOrNull();
    if (userRow == null) {
      throw const NotFoundFailure('Pengguna tidak ditemukan.');
    }
    if (!PasswordHasher.verify(currentPassword, userRow.passwordHash)) {
      throw const AuthenticationFailure('Password saat ini salah.');
    }

    await (_db.update(_db.users)..where((u) => u.id.equals(userId))).write(
      UsersCompanion(
        passwordHash: Value(PasswordHasher.hash(newPassword)),
        updatedAt: Value(DateTimeHelper.nowMillis()),
      ),
    );

    await _auditLogService.log(
      userId: userId,
      action: 'CHANGE_PASSWORD',
      entityType: 'users',
      entityId: userId,
    );
  }

  @override
  Future<void> changePin({
    required String userId,
    required String currentPassword,
    required String newPin,
  }) async {
    if (!RegExp(r'^\d{4,6}$').hasMatch(newPin)) {
      throw const ValidationFailure('PIN baru harus 4 hingga 6 digit angka.');
    }
    final userRow = await (_db.select(_db.users)
          ..where((u) => u.id.equals(userId) & u.deletedAt.isNull()))
        .getSingleOrNull();
    if (userRow == null) {
      throw const NotFoundFailure('Pengguna tidak ditemukan.');
    }
    if (!PasswordHasher.verify(currentPassword, userRow.passwordHash)) {
      throw const AuthenticationFailure('Password saat ini salah.');
    }

    await (_db.update(_db.users)..where((u) => u.id.equals(userId))).write(
      UsersCompanion(
        pinHash: Value(PasswordHasher.hash(newPin)),
        updatedAt: Value(DateTimeHelper.nowMillis()),
      ),
    );

    await _auditLogService.log(
      userId: userId,
      action: 'CHANGE_PIN',
      entityType: 'users',
      entityId: userId,
    );
  }

  @override
  Future<void> logout(String userId) async {
    final now = DateTimeHelper.nowMillis();
    await (_db.update(_db.userSessions)
          ..where((s) => s.userId.equals(userId) & s.isActive.equals(true)))
        .write(
      UserSessionsCompanion(
        isActive: const Value(false),
        endedAt: Value(now),
      ),
    );

    try {
      await _secureStorage.clearActiveSessionId();
    } catch (_) {}

    await _auditLogService.log(
      userId: userId,
      action: 'LOGOUT',
      entityType: 'users',
      entityId: userId,
    );
  }

  Future<void> _createSession({
    required String userId,
    required String deviceId,
    required String loginMethod,
  }) async {
    final now = DateTimeHelper.nowMillis();
    final sessionId = AppUuid.generate();

    await (_db.update(_db.userSessions)
          ..where((s) => s.userId.equals(userId) & s.isActive.equals(true)))
        .write(
      UserSessionsCompanion(
        isActive: const Value(false),
        endedAt: Value(now),
      ),
    );

    await _db.into(_db.userSessions).insert(
          UserSessionsCompanion.insert(
            id: sessionId,
            userId: userId,
            deviceId: deviceId,
            loginMethod: loginMethod,
            startedAt: now,
          ),
        );

    try {
      await _secureStorage.saveActiveSessionId(sessionId);
    } catch (_) {}
  }

  Future<UserEntity> _buildUserEntity(String userId) async {
    final userRow = await (_db.select(_db.users)
          ..where((u) => u.id.equals(userId)))
        .getSingle();
    final roleRow = await (_db.select(_db.roles)
          ..where((r) => r.id.equals(userRow.roleId)))
        .getSingle();

    final joinedPerms = await (_db.select(_db.rolePermissions).join([
      innerJoin(
        _db.permissions,
        _db.permissions.id.equalsExp(_db.rolePermissions.permissionId),
      ),
    ])
          ..where(_db.rolePermissions.roleId.equals(roleRow.id)))
        .get();

    final permissionCodes = joinedPerms
        .map((row) => row.readTable(_db.permissions).code)
        .toSet();

    return UserEntity(
      id: userRow.id,
      username: userRow.username,
      fullName: userRow.fullName,
      roleId: roleRow.id,
      roleCode: roleRow.code,
      roleName: roleRow.name,
      permissions: permissionCodes,
      isActive: userRow.isActive,
      hasPin: userRow.pinHash != null && userRow.pinHash!.isNotEmpty,
      lastLoginAt: userRow.lastLoginAt != null
          ? DateTime.fromMillisecondsSinceEpoch(userRow.lastLoginAt!)
          : null,
    );
  }
}
