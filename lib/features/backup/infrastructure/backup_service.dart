import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/backup/domain/entities/backup_entities.dart';

class BackupService {
  BackupService({
    required AppDatabase db,
    required DeviceIdService deviceIdService,
    required AuditLogService auditLogService,
    Future<String> Function()? resolveDbPath,
    Future<String> Function()? resolveBackupDir,
  })  : _db = db,
        _deviceIdService = deviceIdService,
        _auditLogService = auditLogService,
        _resolveDbPath = resolveDbPath,
        _resolveBackupDir = resolveBackupDir;

  final AppDatabase _db;
  final DeviceIdService _deviceIdService;
  final AuditLogService _auditLogService;
  final Future<String> Function()? _resolveDbPath;
  final Future<String> Function()? _resolveBackupDir;

  Future<String> getDatabaseFilePath() async {
    if (_resolveDbPath != null) return _resolveDbPath();
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'retail_pos.db');
  }

  Future<String> getDefaultBackupDir() async {
    if (_resolveBackupDir != null) return _resolveBackupDir();
    final dir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(dir.path, 'backups'));
    if (!backupDir.existsSync()) {
      backupDir.createSync(recursive: true);
    }
    return backupDir.path;
  }

  Future<BackupRecord> createBackup({
    required UserEntity actor,
    String? customDirectory,
    String prefix = 'retail_pos_backup',
  }) async {
    PermissionGuard.require(actor, PermissionCode.backupRestore);

    // Flush WAL into main SQLite file so backup is transactionally consistent
    await _db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');

    final dbPath = await getDatabaseFilePath();
    final dbFile = File(dbPath);
    if (!dbFile.existsSync()) {
      throw const DatabaseFailure('File database aktif tidak ditemukan.');
    }

    final dbBytes = await dbFile.readAsBytes();
    final checksum = sha256.convert(dbBytes).toString();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final now = DateTime.now();

    final metadata = BackupMetadata(
      appVersion: AppConstants.appVersion,
      schemaVersion: AppConstants.databaseSchemaVersion,
      createdAt: now,
      deviceId: deviceId,
      sha256Checksum: checksum,
      dbSizeBytes: dbBytes.length,
    );

    final archive = Archive()
      ..addFile(ArchiveFile('retail_pos.db', dbBytes.length, dbBytes));

    final metaBytes = utf8.encode(jsonEncode(metadata.toJson()));
    archive.addFile(ArchiveFile('metadata.json', metaBytes.length, metaBytes));

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw const DatabaseFailure('Gagal mengompres file backup.');
    }

    final targetDir = customDirectory ?? await getDefaultBackupDir();
    final dirObj = Directory(targetDir);
    if (!dirObj.existsSync()) {
      dirObj.createSync(recursive: true);
    }

    final fileName = '${prefix}_${now.millisecondsSinceEpoch}.rposbackup';
    final outPath = p.join(targetDir, fileName);
    await File(outPath).writeAsBytes(zipBytes, flush: true);

    await _auditLogService.log(
      userId: actor.id,
      action: 'CREATE_BACKUP',
      entityType: 'system',
      entityId: fileName,
      details: {'path': outPath, 'sha256': checksum},
    );

    return BackupRecord(
      filePath: outPath,
      fileName: fileName,
      metadata: metadata,
    );
  }

  /// Validates archive structure, schema version, and SHA-256 checksum
  /// without modifying the active database.
  Future<BackupMetadata> validateBackupFile(String filePath) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw const NotFoundFailure('File backup tidak ditemukan.');
    }

    final bytes = await file.readAsBytes();
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const ValidationFailure(
        'Format file backup rusak atau bukan arsip Retail POS yang valid.',
      );
    }

    final metaFile = archive.files
        .where((f) => f.name == 'metadata.json')
        .firstOrNull;
    final dbEntry = archive.files
        .where((f) => f.name == 'retail_pos.db')
        .firstOrNull;

    if (metaFile == null || dbEntry == null) {
      throw const ValidationFailure(
        'File backup tidak lengkap (metadata.json atau database tidak ditemukan).',
      );
    }

    BackupMetadata metadata;
    try {
      final metaJson = jsonDecode(utf8.decode(metaFile.content as List<int>))
          as Map<String, dynamic>;
      metadata = BackupMetadata.fromJson(metaJson);
    } catch (_) {
      throw const ValidationFailure('Metadata backup korup.');
    }

    if (metadata.schemaVersion <= 0 ||
        metadata.schemaVersion > AppConstants.databaseSchemaVersion) {
      throw ValidationFailure(
        'Versi skema backup (${metadata.schemaVersion}) tidak kompatibel dengan aplikasi ini (v${AppConstants.databaseSchemaVersion}).',
      );
    }

    final dbBytes = dbEntry.content as List<int>;
    final actualChecksum = sha256.convert(dbBytes).toString();
    if (actualChecksum != metadata.sha256Checksum) {
      throw const ValidationFailure(
        'Validasi checksum SHA-256 gagal. File backup kemungkinan rusak atau dimodifikasi.',
      );
    }

    return metadata;
  }

  /// Restores a validated backup file safely:
  /// 1. Validates backup integrity & checksum first.
  /// 2. Creates a pre-restore safety backup of the current database.
  /// 3. Closes active DB connection, removes WAL/SHM sidecars, and writes restored DB.
  Future<BackupRecord> restoreBackup({
    required UserEntity actor,
    required String backupFilePath,
  }) async {
    PermissionGuard.require(actor, PermissionCode.backupRestore);

    // 1. Validate before touching active DB
    await validateBackupFile(backupFilePath);

    // 2. Create pre-restore safety backup
    final safetyBackup = await createBackup(
      actor: actor,
      prefix: 'pre_restore_safety',
    );

    // 3. Extract validated DB bytes
    final zipBytes = await File(backupFilePath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final dbEntry =
        archive.files.firstWhere((f) => f.name == 'retail_pos.db');
    final restoredDbBytes = dbEntry.content as List<int>;

    // 4. Close active DB connection and replace file atomically
    final dbPath = await getDatabaseFilePath();
    await _db.close();

    final walFile = File('$dbPath-wal');
    final shmFile = File('$dbPath-shm');
    if (walFile.existsSync()) await walFile.delete();
    if (shmFile.existsSync()) await shmFile.delete();

    await File(dbPath).writeAsBytes(restoredDbBytes, flush: true);

    return safetyBackup;
  }

  Future<List<BackupRecord>> listLocalBackups() async {
    final dirPath = await getDefaultBackupDir();
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return [];

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.rposbackup'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    final records = <BackupRecord>[];
    for (final f in files) {
      try {
        final meta = await validateBackupFile(f.path);
        records.add(
          BackupRecord(
            filePath: f.path,
            fileName: p.basename(f.path),
            metadata: meta,
          ),
        );
      } catch (_) {
        // Skip corrupted files in listing
      }
    }
    return records;
  }
}
