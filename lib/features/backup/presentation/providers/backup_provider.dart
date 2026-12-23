import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/backup/domain/entities/backup_entities.dart';
import 'package:retail_pos/features/backup/infrastructure/backup_service.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final localBackupsProvider = FutureProvider<List<BackupRecord>>((ref) {
  return ref.watch(backupServiceProvider).listLocalBackups();
});
