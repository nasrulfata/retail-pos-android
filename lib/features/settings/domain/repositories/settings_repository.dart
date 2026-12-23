import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';

abstract class SettingsRepository {
  Future<StoreSettingsEntity> getSettings();

  Future<StoreSettingsEntity> updateSettings({
    required UserEntity actor,
    required StoreSettingsEntity settings,
  });

  Future<List<AuditLogItem>> getAuditLogs({
    required UserEntity actor,
    String? actionFilter,
    int limit = 100,
  });
}
