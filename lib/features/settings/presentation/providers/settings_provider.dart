import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/settings/data/repositories/local_settings_repository.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
import 'package:retail_pos/features/settings/domain/repositories/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return LocalSettingsRepository(
    db: ref.watch(appDatabaseProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final storeSettingsProvider = FutureProvider<StoreSettingsEntity>((ref) {
  return ref.watch(settingsRepositoryProvider).getSettings();
});

final auditLogActionFilterProvider = StateProvider<String>((ref) => '');

final auditLogsProvider = FutureProvider<List<AuditLogItem>>((ref) async {
  final actor = ref.watch(authProvider).currentUser;
  if (actor == null) return [];
  final filter = ref.watch(auditLogActionFilterProvider);
  return ref
      .watch(settingsRepositoryProvider)
      .getAuditLogs(actor: actor, actionFilter: filter);
});
