import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/inventory/domain/entities/inventory_entities.dart';

abstract class InventoryRepository {
  Future<List<StockMovementEntity>> getMovements({
    String? productId,
    int limit = 100,
  });

  Future<void> adjustStock({
    required UserEntity actor,
    required String productId,
    required double qtyChange,
    required String notes,
  });

  Future<List<StockOpnameEntity>> getOpnames({int limit = 50});

  Future<StockOpnameEntity> createOpname({
    required UserEntity actor,
    required List<StockOpnameItemInput> items,
    String notes = '',
  });
}
