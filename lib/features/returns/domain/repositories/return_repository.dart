import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';

abstract class ReturnRepository {
  Future<List<ReturnableSaleItem>> getReturnableItemsForSale(String saleId);

  Future<SalesReturnEntity> createReturn({
    required UserEntity actor,
    required String saleId,
    required List<ReturnItemInput> items,
    required String reason,
    required String refundMethod,
  });

  Future<void> voidSale({
    required UserEntity actor,
    required String saleId,
    required String reason,
  });

  Future<List<SalesReturnEntity>> getReturns({int limit = 50});
}
