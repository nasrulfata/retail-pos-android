import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/data/repositories/local_auth_repository.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/backup/infrastructure/backup_service.dart';
import 'package:retail_pos/features/settings/data/repositories/local_settings_repository.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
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
  late Directory tempDir;
  late String dbPath;
  late String backupDirPath;
  late AppDatabase db;
  late LocalAuthRepository authRepo;
  late LocalUserRepository userRepo;
  late LocalSettingsRepository settingsRepo;
  late BackupService backupService;
  late UserEntity owner;
  late UserEntity cashier;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('retail_pos_phase7_');
    dbPath = p.join(tempDir.path, 'retail_pos.db');
    backupDirPath = p.join(tempDir.path, 'backups');

    db = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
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
    settingsRepo = LocalSettingsRepository(db: db, auditLogService: auditSvc);
    backupService = BackupService(
      db: db,
      deviceIdService: deviceSvc,
      auditLogService: auditSvc,
      resolveDbPath: () async => dbPath,
      resolveBackupDir: () async => backupDirPath,
    );

    owner = await authRepo.setupInitialOwner(
      storeName: 'Toko Sistem',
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
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('StoreSettings enforces RBAC and persists payment/tax/negative stock',
      () async {
    const newSettings = StoreSettingsEntity(
      storeName: 'Toko Berkah Jaya',
      address: 'Jl. Sudirman 1',
      phone: '0811111111',
      receiptHeader: 'Selamat Datang',
      receiptFooter: 'Terima Kasih',
      taxPercent: 11,
      allowNegativeStock: true,
      autoLockMinutes: 10,
      bankAccountInfo: 'BCA 123456789',
      qrisLabel: 'TOKO BERKAH',
      autoBackupEnabled: true,
    );

    // Cashier cannot update settings
    expect(
      () => settingsRepo.updateSettings(actor: cashier, settings: newSettings),
      throwsA(isA<PermissionDeniedFailure>()),
    );

    final updated = await settingsRepo.updateSettings(
      actor: owner,
      settings: newSettings,
    );
    expect(updated.storeName, 'Toko Berkah Jaya');
    expect(updated.taxPercent, 11);
    expect(updated.allowNegativeStock, isTrue);
    expect(updated.bankAccountInfo, 'BCA 123456789');
    expect(updated.autoBackupEnabled, isTrue);

    final logs = await settingsRepo.getAuditLogs(actor: owner);
    expect(logs.any((l) => l.action == 'UPDATE_SETTINGS'), isTrue);
  });

  test('Backup creates SHA-256 archive, rejects corrupted files, and restores safely',
      () async {
    final backup = await backupService.createBackup(actor: owner);
    expect(File(backup.filePath).existsSync(), isTrue);
    expect(backup.metadata.schemaVersion, AppConstants.databaseSchemaVersion);

    // Valid backup passes validation
    final meta = await backupService.validateBackupFile(backup.filePath);
    expect(meta.sha256Checksum, backup.metadata.sha256Checksum);

    // Corrupted zip file is rejected
    final corruptPath = p.join(tempDir.path, 'corrupt.rposbackup');
    await File(corruptPath).writeAsString('not-a-valid-zip');
    expect(
      () => backupService.validateBackupFile(corruptPath),
      throwsA(isA<ValidationFailure>()),
    );

    // Tampered DB inside valid zip fails SHA-256 checksum
    final tamperedArchive = Archive()
      ..addFile(ArchiveFile('retail_pos.db', 4, [1, 2, 3, 4]))
      ..addFile(
        ArchiveFile(
          'metadata.json',
          100,
          ZipDecoder()
              .decodeBytes(await File(backup.filePath).readAsBytes())
              .files
              .firstWhere((f) => f.name == 'metadata.json')
              .content as List<int>,
        ),
      );
    final tamperedPath = p.join(tempDir.path, 'tampered.rposbackup');
    await File(tamperedPath).writeAsBytes(ZipEncoder().encode(tamperedArchive)!);
    expect(
      () => backupService.validateBackupFile(tamperedPath),
      throwsA(isA<ValidationFailure>()),
    );

    // Restore valid backup creates pre-restore safety backup
    final safety = await backupService.restoreBackup(
      actor: owner,
      backupFilePath: backup.filePath,
    );
    expect(safety.fileName, startsWith('pre_restore_safety_'));
    expect(File(safety.filePath).existsSync(), isTrue);
  });
}
