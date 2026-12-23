import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});

final deviceIdServiceProvider = Provider<DeviceIdService>((ref) {
  return DeviceIdService(ref.watch(secureStorageProvider));
});

final auditLogServiceProvider = Provider<AuditLogService>((ref) {
  return AuditLogService(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
  );
});
