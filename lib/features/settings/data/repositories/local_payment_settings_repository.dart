import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/settings/domain/entities/payment_settings_entities.dart';
import 'package:retail_pos/features/settings/domain/repositories/payment_settings_repository.dart';

class LocalPaymentSettingsRepository implements PaymentSettingsRepository {
  LocalPaymentSettingsRepository({
    required AppDatabase db,
    required AuditLogService auditLogService,
  })  : _db = db,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final AuditLogService _auditLogService;

  static const String _keyShowOnReceipt = 'show_payment_info_on_receipt';

  @override
  Future<List<PaymentMethodConfigEntity>> getPaymentMethods({
    bool activeOnly = false,
  }) async {
    final query = _db.select(_db.paymentMethods)
      ..orderBy([(m) => OrderingTerm.asc(m.sortOrder)]);
    if (activeOnly) {
      query.where((m) => m.isActive.equals(true));
    }
    final rows = await query.get();
    return rows
        .map(
          (r) => PaymentMethodConfigEntity(
            id: r.id,
            code: r.code,
            name: r.name,
            description: r.description,
            iconName: r.iconName,
            isActive: r.isActive,
            sortOrder: r.sortOrder,
          ),
        )
        .toList();
  }

  @override
  Future<void> setPaymentMethodActive({
    required UserEntity actor,
    required String methodId,
    required bool isActive,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);
    final now = DateTimeHelper.nowMillis();
    await (_db.update(_db.paymentMethods)..where((m) => m.id.equals(methodId)))
        .write(
      PaymentMethodsCompanion(
        isActive: Value(isActive),
        updatedAt: Value(now),
      ),
    );
    await _auditLogService.log(
      userId: actor.id,
      action: 'UPDATE_PAYMENT_METHOD',
      entityType: 'payment_methods',
      entityId: methodId,
      details: {'is_active': isActive},
    );
  }

  @override
  Future<List<BankAccountEntity>> getBankAccounts({
    bool activeOnly = false,
  }) async {
    final query = _db.select(_db.paymentBankAccounts)
      ..where((b) => b.deletedAt.isNull())
      ..orderBy([
        (b) => OrderingTerm.desc(b.isDefault),
        (b) => OrderingTerm.asc(b.bankName),
      ]);
    if (activeOnly) {
      query.where((b) => b.isActive.equals(true));
    }
    final rows = await query.get();
    return rows.map(_mapBank).toList();
  }

  @override
  Future<BankAccountEntity> saveBankAccount({
    required UserEntity actor,
    String? id,
    required String bankName,
    required String accountHolder,
    required String accountNumber,
    String description = '',
    bool isDefault = false,
    bool isActive = true,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);

    final cleanBank = bankName.trim();
    final cleanHolder = accountHolder.trim();
    final cleanNumber = accountNumber.trim();

    if (cleanBank.isEmpty) {
      throw const ValidationFailure('Nama bank wajib diisi.');
    }
    if (cleanHolder.isEmpty) {
      throw const ValidationFailure('Nama pemilik rekening wajib diisi.');
    }
    if (cleanNumber.isEmpty) {
      throw const ValidationFailure('Nomor rekening wajib diisi.');
    }
    if (!RegExp(r'^[0-9\- ]{5,32}$').hasMatch(cleanNumber)) {
      throw const ValidationFailure(
        'Nomor rekening hanya boleh berisi angka, spasi, atau tanda hubung (5-32 karakter).',
      );
    }

    final now = DateTimeHelper.nowMillis();
    final targetId = id ?? AppUuid.generate();

    await _db.transaction(() async {
      if (isDefault) {
        await _db.update(_db.paymentBankAccounts).write(
              const PaymentBankAccountsCompanion(isDefault: Value(false)),
            );
      }

      if (id == null) {
        await _db.into(_db.paymentBankAccounts).insert(
              PaymentBankAccountsCompanion.insert(
                id: targetId,
                bankName: cleanBank,
                accountHolder: cleanHolder,
                accountNumber: cleanNumber,
                description: Value(description.trim()),
                isDefault: Value(isDefault),
                isActive: Value(isActive),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (_db.update(_db.paymentBankAccounts)
              ..where((b) => b.id.equals(id)))
            .write(
          PaymentBankAccountsCompanion(
            bankName: Value(cleanBank),
            accountHolder: Value(cleanHolder),
            accountNumber: Value(cleanNumber),
            description: Value(description.trim()),
            isDefault: Value(isDefault),
            isActive: Value(isActive),
            updatedAt: Value(now),
          ),
        );
      }

      await _auditLogService.log(
        userId: actor.id,
        action: id == null ? 'CREATE_BANK_ACCOUNT' : 'UPDATE_BANK_ACCOUNT',
        entityType: 'payment_bank_accounts',
        entityId: targetId,
        details: {'bank_name': cleanBank, 'account_number': cleanNumber},
      );
    });

    final row = await (_db.select(_db.paymentBankAccounts)
          ..where((b) => b.id.equals(targetId)))
        .getSingle();
    return _mapBank(row);
  }

  @override
  Future<void> deleteBankAccount({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);
    final now = DateTimeHelper.nowMillis();
    await (_db.update(_db.paymentBankAccounts)..where((b) => b.id.equals(id)))
        .write(
      PaymentBankAccountsCompanion(
        deletedAt: Value(now),
        isActive: const Value(false),
        isDefault: const Value(false),
        updatedAt: Value(now),
      ),
    );
    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_BANK_ACCOUNT',
      entityType: 'payment_bank_accounts',
      entityId: id,
    );
  }

  @override
  Future<List<QrisConfigEntity>> getQrisConfigs({
    bool activeOnly = false,
  }) async {
    final query = _db.select(_db.paymentQrisConfigs)
      ..where((q) => q.deletedAt.isNull())
      ..orderBy([
        (q) => OrderingTerm.desc(q.isDefault),
        (q) => OrderingTerm.asc(q.merchantName),
      ]);
    if (activeOnly) {
      query.where((q) => q.isActive.equals(true));
    }
    final rows = await query.get();
    return rows.map(_mapQris).toList();
  }

  @override
  Future<QrisConfigEntity> saveQrisConfig({
    required UserEntity actor,
    String? id,
    required String merchantName,
    String ownerName = '',
    String? imagePath,
    String description = '',
    bool isDefault = false,
    bool isActive = true,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);
    final cleanMerchant = merchantName.trim();
    if (cleanMerchant.isEmpty) {
      throw const ValidationFailure('Nama merchant QRIS wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();
    final targetId = id ?? AppUuid.generate();

    await _db.transaction(() async {
      if (isDefault) {
        await _db.update(_db.paymentQrisConfigs).write(
              const PaymentQrisConfigsCompanion(isDefault: Value(false)),
            );
      }

      if (id == null) {
        await _db.into(_db.paymentQrisConfigs).insert(
              PaymentQrisConfigsCompanion.insert(
                id: targetId,
                merchantName: cleanMerchant,
                ownerName: Value(ownerName.trim()),
                imagePath: Value(imagePath),
                description: Value(description.trim()),
                isDefault: Value(isDefault),
                isActive: Value(isActive),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (_db.update(_db.paymentQrisConfigs)
              ..where((q) => q.id.equals(id)))
            .write(
          PaymentQrisConfigsCompanion(
            merchantName: Value(cleanMerchant),
            ownerName: Value(ownerName.trim()),
            imagePath: Value(imagePath),
            description: Value(description.trim()),
            isDefault: Value(isDefault),
            isActive: Value(isActive),
            updatedAt: Value(now),
          ),
        );
      }

      await _auditLogService.log(
        userId: actor.id,
        action: id == null ? 'CREATE_QRIS' : 'UPDATE_QRIS',
        entityType: 'payment_qris',
        entityId: targetId,
        details: {'merchant_name': cleanMerchant},
      );
    });

    final row = await (_db.select(_db.paymentQrisConfigs)
          ..where((q) => q.id.equals(targetId)))
        .getSingle();
    return _mapQris(row);
  }

  @override
  Future<void> deleteQrisConfig({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);
    final now = DateTimeHelper.nowMillis();
    await (_db.update(_db.paymentQrisConfigs)..where((q) => q.id.equals(id)))
        .write(
      PaymentQrisConfigsCompanion(
        deletedAt: Value(now),
        isActive: const Value(false),
        isDefault: const Value(false),
        updatedAt: Value(now),
      ),
    );
    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_QRIS',
      entityType: 'payment_qris',
      entityId: id,
    );
  }

  @override
  Future<bool> getShowPaymentInfoOnReceipt() async {
    final row = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals(_keyShowOnReceipt)))
        .getSingleOrNull();
    if (row == null) return true;
    return row.value != 'false';
  }

  @override
  Future<void> setShowPaymentInfoOnReceipt({
    required UserEntity actor,
    required bool show,
  }) async {
    PermissionGuard.require(actor, PermissionCode.settingsManage);
    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: _keyShowOnReceipt,
            value: show ? 'true' : 'false',
            updatedAt: DateTimeHelper.nowMillis(),
          ),
        );
  }

  BankAccountEntity _mapBank(PaymentBankAccountRow r) {
    return BankAccountEntity(
      id: r.id,
      bankName: r.bankName,
      accountHolder: r.accountHolder,
      accountNumber: r.accountNumber,
      description: r.description,
      isDefault: r.isDefault,
      isActive: r.isActive,
    );
  }

  QrisConfigEntity _mapQris(PaymentQrisRow r) {
    return QrisConfigEntity(
      id: r.id,
      merchantName: r.merchantName,
      ownerName: r.ownerName,
      imagePath: r.imagePath,
      description: r.description,
      isDefault: r.isDefault,
      isActive: r.isActive,
    );
  }
}
