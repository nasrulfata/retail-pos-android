import 'package:equatable/equatable.dart';

class ReturnableSaleItem extends Equatable {
  const ReturnableSaleItem({
    required this.saleItemId,
    required this.productId,
    this.variantId,
    required this.productName,
    required this.sku,
    required this.sellPrice,
    required this.purchasedQty,
    required this.alreadyReturnedQty,
    required this.lineTotal,
  });

  final String saleItemId;
  final String productId;
  final String? variantId;
  final String productName;
  final String sku;
  final int sellPrice;
  final double purchasedQty;
  final double alreadyReturnedQty;
  final int lineTotal;

  double get remainingQty {
    final rem = purchasedQty - alreadyReturnedQty;
    return rem < 0 ? 0 : rem;
  }

  int get unitRefundAmount =>
      purchasedQty > 0 ? (lineTotal / purchasedQty).round() : sellPrice;

  @override
  List<Object?> get props => [
        saleItemId,
        productId,
        variantId,
        productName,
        sku,
        sellPrice,
        purchasedQty,
        alreadyReturnedQty,
        lineTotal,
      ];
}

class ReturnItemInput extends Equatable {
  const ReturnItemInput({
    required this.saleItemId,
    required this.productId,
    this.variantId,
    required this.qty,
    required this.condition, // good | damaged
    required this.refundAmount,
  });

  final String saleItemId;
  final String productId;
  final String? variantId;
  final double qty;
  final String condition;
  final int refundAmount;

  bool get shouldRestock => condition == 'good';

  @override
  List<Object?> get props =>
      [saleItemId, productId, variantId, qty, condition, refundAmount];
}

class SalesReturnEntity extends Equatable {
  const SalesReturnEntity({
    required this.id,
    required this.returnNumber,
    required this.saleId,
    required this.invoiceNumber,
    required this.userId,
    required this.reason,
    required this.refundAmount,
    required this.refundMethod,
    required this.returnedAt,
  });

  final String id;
  final String returnNumber;
  final String saleId;
  final String invoiceNumber;
  final String userId;
  final String reason;
  final int refundAmount;
  final String refundMethod;
  final DateTime returnedAt;

  @override
  List<Object?> get props => [
        id,
        returnNumber,
        saleId,
        invoiceNumber,
        userId,
        reason,
        refundAmount,
        refundMethod,
        returnedAt,
      ];
}
