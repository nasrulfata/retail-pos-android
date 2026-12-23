import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';

class ProductInput {
  const ProductInput({
    required this.sku,
    this.barcode,
    required this.name,
    this.categoryId,
    this.unitId,
    required this.costPrice,
    required this.sellPrice,
    this.wholesalePrice = 0,
    this.stockQty = 0,
    this.minStock = 0,
    this.description = '',
    this.imagePath,
    this.isActive = true,
    this.extraBarcodes = const [],
    this.variants = const [],
  });

  final String sku;
  final String? barcode;
  final String name;
  final String? categoryId;
  final String? unitId;
  final int costPrice;
  final int sellPrice;
  final int wholesalePrice;
  final double stockQty;
  final double minStock;
  final String description;
  final String? imagePath;
  final bool isActive;
  final List<String> extraBarcodes;
  final List<ProductVariantInput> variants;
}

class ProductVariantInput {
  const ProductVariantInput({
    this.id,
    required this.sku,
    this.barcode,
    required this.name,
    required this.costPrice,
    required this.sellPrice,
    this.stockQty = 0,
    this.isActive = true,
  });

  final String? id;
  final String sku;
  final String? barcode;
  final String name;
  final int costPrice;
  final int sellPrice;
  final double stockQty;
  final bool isActive;
}

abstract class ProductRepository {
  Future<List<ProductEntity>> search({
    String query = '',
    String? categoryId,
    bool activeOnly = false,
    int limit = 100,
    int offset = 0,
  });

  Future<ProductEntity?> findByBarcode(String barcode);

  Future<ProductEntity?> getById(String id);

  Future<ProductEntity> create({
    required UserEntity actor,
    required ProductInput input,
  });

  Future<ProductEntity> update({
    required UserEntity actor,
    required String id,
    required ProductInput input,
  });

  Future<void> delete({
    required UserEntity actor,
    required String id,
  });

  Future<int> importProducts({
    required UserEntity actor,
    required List<ProductInput> items,
  });

  Future<List<ProductEntity>> getAllForExport();
}
