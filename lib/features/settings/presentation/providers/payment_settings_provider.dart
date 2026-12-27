import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/settings/data/repositories/local_payment_settings_repository.dart';
import 'package:retail_pos/features/settings/domain/entities/payment_settings_entities.dart';
import 'package:retail_pos/features/settings/domain/repositories/payment_settings_repository.dart';

final paymentSettingsRepositoryProvider =
    Provider<PaymentSettingsRepository>((ref) {
  return LocalPaymentSettingsRepository(
    db: ref.watch(appDatabaseProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final paymentMethodsProvider =
    FutureProvider<List<PaymentMethodConfigEntity>>((ref) {
  return ref.watch(paymentSettingsRepositoryProvider).getPaymentMethods();
});

final activePaymentMethodsProvider =
    FutureProvider<List<PaymentMethodConfigEntity>>((ref) {
  return ref
      .watch(paymentSettingsRepositoryProvider)
      .getPaymentMethods(activeOnly: true);
});

final bankAccountsProvider = FutureProvider<List<BankAccountEntity>>((ref) {
  return ref.watch(paymentSettingsRepositoryProvider).getBankAccounts();
});

final activeBankAccountsProvider =
    FutureProvider<List<BankAccountEntity>>((ref) {
  return ref
      .watch(paymentSettingsRepositoryProvider)
      .getBankAccounts(activeOnly: true);
});

final qrisConfigsProvider = FutureProvider<List<QrisConfigEntity>>((ref) {
  return ref.watch(paymentSettingsRepositoryProvider).getQrisConfigs();
});

final activeQrisConfigsProvider = FutureProvider<List<QrisConfigEntity>>((ref) {
  return ref
      .watch(paymentSettingsRepositoryProvider)
      .getQrisConfigs(activeOnly: true);
});

final showPaymentInfoOnReceiptProvider = FutureProvider<bool>((ref) {
  return ref
      .watch(paymentSettingsRepositoryProvider)
      .getShowPaymentInfoOnReceipt();
});
