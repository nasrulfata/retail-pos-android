import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';

class AuditLogService {
  AuditLogService({
    required AppDatabase db,
    required DeviceIdService deviceIdService,
  })  : _db = db,
        _deviceIdService = deviceIdService;

  final AppDatabase _db;
  final DeviceIdService _deviceIdService;

  Future<void> log({
    String? userId,
    required String action,
    required String entityType,
    required String entityId,
    Map<String, dynamic>? details,
  }) async {
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    await _db.into(_db.auditLogs).insert(
          AuditLogsCompanion.insert(
            id: AppUuid.generate(),
            userId: Value(userId),
            action: action,
            entityType: entityType,
            entityId: entityId,
            detailsJson: Value(jsonEncode(details ?? <String, dynamic>{})),
            deviceId: Value(deviceId),
            createdAt: DateTimeHelper.nowMillis(),
          ),
        );
  }
}
