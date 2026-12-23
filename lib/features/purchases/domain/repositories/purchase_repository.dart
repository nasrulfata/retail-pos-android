import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/purchases/domain/entities/purchase_entities.dart';

abstract class PurchaseRepository {
  Future<List<PurchaseEntity>> getPurchases({int limit = 50});

  Future<PurchaseEntity> createPurchase({
    required UserEntity actor,
    required String supplierId,
    required List<PurchaseItemInput> items,
    int discountAmount = 0,
    required int paidAmount,
    String notes = '',
  });
}
