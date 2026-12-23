import 'package:equatable/equatable.dart';

class ProductVariantEntity extends Equatable {
  const ProductVariantEntity({
    required this.id,
    required this.productId,
    required this.sku,
    this.barcode,
    required this.name,
    required this.costPrice,
    required this.sellPrice,
    required this.stockQty,
    required this.isActive,
  });

  final String id;
  final String productId;
  final String sku;
  final String? barcode;
  final String name;
  final int costPrice;
  final int sellPrice;
  final double stockQty;
  final bool isActive;

  @override
  List<Object?> get props => [
        id,
        productId,
        sku,
        barcode,
        name,
        costPrice,
        sellPrice,
        stockQty,
        isActive,
      ];
}

class ProductBarcodeEntity extends Equatable {
  const ProductBarcodeEntity({
    required this.id,
    required this.productId,
    this.variantId,
    required this.barcode,
    required this.isPrimary,
  });

  final String id;
  final String productId;
  final String? variantId;
  final String barcode;
  final bool isPrimary;

  @override
  List<Object?> get props => [id, productId, variantId, barcode, isPrimary];
}

class ProductEntity extends Equatable {
  const ProductEntity({
    required this.id,
    required this.sku,
    this.barcode,
    required this.name,
    this.categoryId,
    this.categoryName,
    this.unitId,
    this.unitCode,
    required this.costPrice,
    required this.sellPrice,
    required this.wholesalePrice,
    required this.stockQty,
    required this.minStock,
    required this.description,
    this.imagePath,
    required this.isActive,
    required this.hasVariants,
    this.variants = const [],
    this.extraBarcodes = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String sku;
  final String? barcode;
  final String name;
  final String? categoryId;
  final String? categoryName;
  final String? unitId;
  final String? unitCode;
  final int costPrice;
  final int sellPrice;
  final int wholesalePrice;
  final double stockQty;
  final double minStock;
  final String description;
  final String? imagePath;
  final bool isActive;
  final bool hasVariants;
  final List<ProductVariantEntity> variants;
  final List<ProductBarcodeEntity> extraBarcodes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isLowStock => stockQty > 0 && stockQty <= minStock;
  bool get isOutOfStock => stockQty <= 0;

  @override
  List<Object?> get props => [
        id,
        sku,
        barcode,
        name,
        categoryId,
        unitId,
        costPrice,
        sellPrice,
        wholesalePrice,
        stockQty,
        minStock,
        description,
        imagePath,
        isActive,
        hasVariants,
        variants,
        extraBarcodes,
        createdAt,
        updatedAt,
      ];
}
