import 'package:equatable/equatable.dart';

class PurchaseItemInput extends Equatable {
  const PurchaseItemInput({
    required this.productId,
    this.variantId,
    required this.productName,
    required this.sku,
    required this.qty,
    required this.buyPrice,
    this.discountAmount = 0,
  });

  final String productId;
  final String? variantId;
  final String productName;
  final String sku;
  final double qty;
  final int buyPrice;
  final int discountAmount;

  int get lineTotal {
    final total = (buyPrice * qty).round() - discountAmount;
    return total < 0 ? 0 : total;
  }

  /// Effective unit cost after item discount, used for Moving Weighted Average HPP.
  int get netUnitCost {
    if (qty <= 0) return buyPrice;
    return (lineTotal / qty).round();
  }

  @override
  List<Object?> get props => [
        productId,
        variantId,
        productName,
        sku,
        qty,
        buyPrice,
        discountAmount,
      ];
}

class PurchaseEntity extends Equatable {
  const PurchaseEntity({
    required this.id,
    required this.purchaseNumber,
    required this.supplierId,
    required this.supplierName,
    required this.userId,
    required this.status,
    required this.subtotal,
    required this.discountAmount,
    required this.totalAmount,
    required this.paidAmount,
    required this.notes,
    required this.purchasedAt,
    this.items = const [],
  });

  final String id;
  final String purchaseNumber;
  final String supplierId;
  final String supplierName;
  final String userId;
  final String status;
  final int subtotal;
  final int discountAmount;
  final int totalAmount;
  final int paidAmount;
  final String notes;
  final DateTime purchasedAt;
  final List<PurchaseItemInput> items;

  /// Moving Weighted Average HPP formula:
  /// If existing stock <= 0, new HPP = newUnitCost.
  /// Otherwise: ((oldStock * oldCost) + (addedQty * newUnitCost)) / (oldStock + addedQty).
  static int calculateMovingWeightedAverageCost({
    required double oldStock,
    required int oldCost,
    required double addedQty,
    required int newUnitCost,
  }) {
    if (addedQty <= 0) return oldCost;
    if (oldStock <= 0) return newUnitCost;
    final totalQty = oldStock + addedQty;
    if (totalQty <= 0) return newUnitCost;
    final totalValue = (oldStock * oldCost) + (addedQty * newUnitCost);
    return (totalValue / totalQty).round();
  }

  @override
  List<Object?> get props => [
        id,
        purchaseNumber,
        supplierId,
        supplierName,
        userId,
        status,
        subtotal,
        discountAmount,
        totalAmount,
        paidAmount,
        notes,
        purchasedAt,
        items,
      ];
}
