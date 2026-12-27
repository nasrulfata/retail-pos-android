import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/settings/domain/entities/payment_settings_entities.dart';

abstract class PaymentSettingsRepository {
  Future<List<PaymentMethodConfigEntity>> getPaymentMethods({
    bool activeOnly = false,
  });

  Future<void> setPaymentMethodActive({
    required UserEntity actor,
    required String methodId,
    required bool isActive,
  });

  Future<List<BankAccountEntity>> getBankAccounts({bool activeOnly = false});

  Future<BankAccountEntity> saveBankAccount({
    required UserEntity actor,
    String? id,
    required String bankName,
    required String accountHolder,
    required String accountNumber,
    String description = '',
    bool isDefault = false,
    bool isActive = true,
  });

  Future<void> deleteBankAccount({
    required UserEntity actor,
    required String id,
  });

  Future<List<QrisConfigEntity>> getQrisConfigs({bool activeOnly = false});

  Future<QrisConfigEntity> saveQrisConfig({
    required UserEntity actor,
    String? id,
    required String merchantName,
    String ownerName = '',
    String? imagePath,
    String description = '',
    bool isDefault = false,
    bool isActive = true,
  });

  Future<void> deleteQrisConfig({
    required UserEntity actor,
    required String id,
  });

  Future<bool> getShowPaymentInfoOnReceipt();

  Future<void> setShowPaymentInfoOnReceipt({
    required UserEntity actor,
    required bool show,
  });
}
