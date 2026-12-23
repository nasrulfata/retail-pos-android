import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/inventory/data/repositories/local_inventory_repository.dart';
import 'package:retail_pos/features/inventory/domain/entities/inventory_entities.dart';
import 'package:retail_pos/features/inventory/domain/repositories/inventory_repository.dart';

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  return LocalInventoryRepository(
    db: ref.watch(appDatabaseProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final stockMovementsProvider = FutureProvider<List<StockMovementEntity>>((ref) {
  return ref.watch(inventoryRepositoryProvider).getMovements();
});

final stockOpnamesProvider = FutureProvider<List<StockOpnameEntity>>((ref) {
  return ref.watch(inventoryRepositoryProvider).getOpnames();
});
