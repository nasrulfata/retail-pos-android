import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/purchases/data/repositories/local_purchase_repository.dart';
import 'package:retail_pos/features/purchases/domain/entities/purchase_entities.dart';
import 'package:retail_pos/features/purchases/domain/repositories/purchase_repository.dart';

final purchaseRepositoryProvider = Provider<PurchaseRepository>((ref) {
  return LocalPurchaseRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final purchasesListProvider = FutureProvider<List<PurchaseEntity>>((ref) {
  return ref.watch(purchaseRepositoryProvider).getPurchases();
});
