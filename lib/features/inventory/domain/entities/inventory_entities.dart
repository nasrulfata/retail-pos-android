import 'package:equatable/equatable.dart';

class StockMovementEntity extends Equatable {
  const StockMovementEntity({
    required this.id,
    required this.productId,
    required this.productName,
    this.variantId,
    required this.movementType,
    required this.referenceType,
    required this.referenceId,
    required this.qtyChange,
    required this.stockBefore,
    required this.stockAfter,
    required this.costPrice,
    required this.notes,
    required this.userId,
    required this.createdAt,
  });

  final String id;
  final String productId;
  final String productName;
  final String? variantId;
  final String movementType;
  final String referenceType;
  final String referenceId;
  final double qtyChange;
  final double stockBefore;
  final double stockAfter;
  final int costPrice;
  final String notes;
  final String userId;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        productId,
        productName,
        variantId,
        movementType,
        referenceType,
        referenceId,
        qtyChange,
        stockBefore,
        stockAfter,
        costPrice,
        notes,
        userId,
        createdAt,
      ];
}

class StockOpnameItemInput extends Equatable {
  const StockOpnameItemInput({
    required this.productId,
    required this.productName,
    required this.systemQty,
    required this.physicalQty,
    this.notes = '',
  });

  final String productId;
  final String productName;
  final double systemQty;
  final double physicalQty;
  final String notes;

  double get differenceQty => physicalQty - systemQty;

  @override
  List<Object?> get props =>
      [productId, productName, systemQty, physicalQty, notes];
}

class StockOpnameEntity extends Equatable {
  const StockOpnameEntity({
    required this.id,
    required this.opnameNumber,
    required this.userId,
    required this.status,
    required this.notes,
    required this.opnameAt,
    this.itemsCount = 0,
  });

  final String id;
  final String opnameNumber;
  final String userId;
  final String status;
  final String notes;
  final DateTime opnameAt;
  final int itemsCount;

  @override
  List<Object?> get props =>
      [id, opnameNumber, userId, status, notes, opnameAt, itemsCount];
}
