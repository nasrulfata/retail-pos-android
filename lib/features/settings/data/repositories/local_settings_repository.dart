import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
import 'package:retail_pos/features/settings/domain/repositories/settings_repository.dart';

class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository({
    required AppDatabase db,
    required AuditLogService auditLogService,
  })  : _db = db,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final AuditLogService _auditLogService;

  static const String _keyBankAccount = 'payment_bank_account';
  static const String _keyQrisLabel = 'payment_qris_label';
  static const String _keyAutoBackup = 'auto_backup_enabled';

  @override
  Future<StoreSettingsEntity> getSettings() async {
    final store = await (_db.select(_db.storeSettings)
          ..where((s) => s.id.equals(AppConstants.defaultStoreId)))
        .getSingleOrNull();

    final appRows = await _db.select(_db.appSettings).get();
    final appMap = {for (final r in appRows) r.key: r.value};

    return StoreSettingsEntity(
      storeName: store?.storeName ?? AppConstants.appName,
      address: store?.address ?? '',
      phone: store?.phone ?? '',
      receiptHeader: store?.receiptHeader ?? '',
      receiptFooter: store?.receiptFooter ?? 'Terima kasih\nSelamat berbelanja',
      taxPercent: store?.taxPercent ?? 0,
      allowNegativeStock: store?.allowNegativeStock ?? false,
      autoLockMinutes: store?.autoLockMinutes ?? 15,
      bankAccountInfo: appMap[_keyBankAccount] ?? '',
      qrisLabel: appMap[_keyQrisLabel] ?? '',
      autoBackupEnabled: appMap[_keyAutoBackup] == 'true',
    );
  }

  @override
  Future<StoreSettingsEntity> updateSettings({
    required UserEntity actor,
    required StoreSettingsEntity settings,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);
    if (settings.storeName.trim().isEmpty) {
      throw const ValidationFailure('Nama toko wajib diisi.');
    }
    if (settings.taxPercent < 0 || settings.taxPercent > 100) {
      throw const ValidationFailure('Pajak harus antara 0% dan 100%.');
    }
    if (settings.autoLockMinutes < 1) {
      throw const ValidationFailure('Auto-lock minimal 1 menit.');
    }

    final current = await getSettings();
    if (settings.allowNegativeStock != current.allowNegativeStock &&
        actor.roleCode != RoleCode.owner) {
      throw const PermissionDeniedFailure(
        'Hanya Owner yang dapat mengubah kebijakan stok negatif.',
      );
    }

    final now = DateTimeHelper.nowMillis();
    await _db.transaction(() async {
      await (_db.update(_db.storeSettings)
            ..where((s) => s.id.equals(AppConstants.defaultStoreId)))
          .write(
        StoreSettingsCompanion(
          storeName: Value(settings.storeName.trim()),
          address: Value(settings.address.trim()),
          phone: Value(settings.phone.trim()),
          receiptHeader: Value(settings.receiptHeader.trim()),
          receiptFooter: Value(settings.receiptFooter.trim()),
          taxPercent: Value(settings.taxPercent),
          allowNegativeStock: Value(settings.allowNegativeStock),
          autoLockMinutes: Value(settings.autoLockMinutes),
          updatedAt: Value(now),
        ),
      );

      await _upsertAppSetting(
        _keyBankAccount,
        settings.bankAccountInfo.trim(),
        now,
      );
      await _upsertAppSetting(_keyQrisLabel, settings.qrisLabel.trim(), now);
      await _upsertAppSetting(
        _keyAutoBackup,
        settings.autoBackupEnabled ? 'true' : 'false',
        now,
      );

      await _auditLogService.log(
        userId: actor.id,
        action: 'UPDATE_SETTINGS',
        entityType: 'store_settings',
        entityId: AppConstants.defaultStoreId,
        details: {
          'store_name': settings.storeName.trim(),
          'allow_negative_stock': settings.allowNegativeStock,
          'tax_percent': settings.taxPercent,
        },
      );
    });

    return getSettings();
  }

  Future<void> _upsertAppSetting(String key, String value, int now) async {
    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: value,
            updatedAt: now,
          ),
        );
  }

  @override
  Future<List<AuditLogItem>> getAuditLogs({
    required UserEntity actor,
    String? actionFilter,
    int limit = 100,
  }) async {
    PermissionGuard.require(actor, PermissionCode.auditLogsView);

    final query = _db.select(_db.auditLogs)
      ..orderBy([(l) => OrderingTerm.desc(l.createdAt)])
      ..limit(limit);
    if (actionFilter != null && actionFilter.trim().isNotEmpty) {
      query.where((l) => l.action.like('%${actionFilter.trim()}%'));
    }

    final rows = await query.get();
    final users = await _db.select(_db.users).get();
    final userMap = {for (final u in users) u.id: u.fullName};

    return rows
        .map(
          (r) => AuditLogItem(
            id: r.id,
            userId: r.userId,
            userName: r.userId != null ? (userMap[r.userId] ?? 'User') : 'System',
            action: r.action,
            entityType: r.entityType,
            entityId: r.entityId,
            detailsJson: r.detailsJson,
            createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
          ),
        )
        .toList();
  }
}
