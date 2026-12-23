import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';

abstract class PosRepository {
  Future<String> generateInvoiceNumber();

  Future<SaleEntity> checkout({
    required UserEntity actor,
    required String shiftId,
    String? customerId,
    required List<CartItem> items,
    required List<PaymentEntry> payments,
    int transactionDiscount = 0,
    int taxAmount = 0,
    int extraFee = 0,
    String notes = '',
    String? resumeSaleId,
  });

  Future<SaleEntity> saveHeldOrDraft({
    required UserEntity actor,
    String? shiftId,
    String? customerId,
    required List<CartItem> items,
    required String status, // draft | held
    int transactionDiscount = 0,
    int taxAmount = 0,
    int extraFee = 0,
    String notes = '',
    String? existingSaleId,
  });

  Future<List<SaleEntity>> getHeldAndDraftSales();

  Future<SaleEntity?> getSaleById(String saleId);

  Future<void> deleteHeldOrDraft({
    required UserEntity actor,
    required String saleId,
  });

  Future<List<SaleEntity>> getRecentCompletedSales({int limit = 50});
}
