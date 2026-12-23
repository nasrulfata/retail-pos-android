import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';

class LocalProductRepository implements ProductRepository {
  LocalProductRepository({
    required AppDatabase db,
    required DeviceIdService deviceIdService,
    required AuditLogService auditLogService,
  })  : _db = db,
        _deviceIdService = deviceIdService,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final DeviceIdService _deviceIdService;
  final AuditLogService _auditLogService;

  @override
  Future<List<ProductEntity>> search({
    String query = '',
    String? categoryId,
    bool activeOnly = false,
    int limit = 100,
    int offset = 0,
  }) async {
    final cleanQuery = query.trim().toLowerCase();

    final selectQuery = _db.select(_db.products)
      ..where((p) => p.deletedAt.isNull())
      ..orderBy([(p) => OrderingTerm.asc(p.name)])
      ..limit(limit, offset: offset);

    if (activeOnly) {
      selectQuery.where((p) => p.isActive.equals(true));
    }
    if (categoryId != null && categoryId.isNotEmpty) {
      selectQuery.where((p) => p.categoryId.equals(categoryId));
    }
    if (cleanQuery.isNotEmpty) {
      final matchingBarcodeProductIds = await (_db.select(_db.productBarcodes)
            ..where((b) => b.barcode.lower().like('%$cleanQuery%')))
          .map((b) => b.productId)
          .get();

      selectQuery.where(
        (p) =>
            p.name.lower().like('%$cleanQuery%') |
            p.sku.lower().like('%$cleanQuery%') |
            p.barcode.lower().like('%$cleanQuery%') |
            p.id.isIn(matchingBarcodeProductIds),
      );
    }

    final rows = await selectQuery.get();
    return _hydrateProducts(rows);
  }

  @override
  Future<ProductEntity?> findByBarcode(String barcode) async {
    final clean = barcode.trim();
    if (clean.isEmpty) return null;

    // 1. Check primary barcode on products table
    final direct = await (_db.select(_db.products)
          ..where((p) => p.barcode.equals(clean) & p.deletedAt.isNull()))
        .getSingleOrNull();
    if (direct != null) {
      final hydrated = await _hydrateProducts([direct]);
      return hydrated.firstOrNull;
    }

    // 2. Check multi-barcodes table
    final extra = await (_db.select(_db.productBarcodes)
          ..where((b) => b.barcode.equals(clean)))
        .getSingleOrNull();
    if (extra != null) {
      return getById(extra.productId);
    }

    // 3. Check product variants barcode
    final variant = await (_db.select(_db.productVariants)
          ..where((v) => v.barcode.equals(clean) & v.deletedAt.isNull()))
        .getSingleOrNull();
    if (variant != null) {
      return getById(variant.productId);
    }

    return null;
  }

  @override
  Future<ProductEntity?> getById(String id) async {
    final row = await (_db.select(_db.products)
          ..where((p) => p.id.equals(id) & p.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) return null;
    final hydrated = await _hydrateProducts([row]);
    return hydrated.firstOrNull;
  }

  @override
  Future<ProductEntity> create({
    required UserEntity actor,
    required ProductInput input,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    _validateInput(input);

    final cleanSku = input.sku.trim().toUpperCase();
    final cleanBarcode = _normalizeNullable(input.barcode);
    await _ensureUniqueSkuAndBarcodes(
      sku: cleanSku,
      primaryBarcode: cleanBarcode,
      extraBarcodes: input.extraBarcodes,
      variants: input.variants,
    );

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final productId = AppUuid.generate();

    await _db.transaction(() async {
      await _db.into(_db.products).insert(
            ProductsCompanion.insert(
              id: productId,
              sku: cleanSku,
              barcode: Value(cleanBarcode),
              name: input.name.trim(),
              categoryId: Value(_normalizeNullable(input.categoryId)),
              unitId: Value(_normalizeNullable(input.unitId)),
              costPrice: Value(input.costPrice),
              sellPrice: Value(input.sellPrice),
              wholesalePrice: Value(input.wholesalePrice),
              stockQty: Value(input.stockQty),
              minStock: Value(input.minStock),
              description: Value(input.description.trim()),
              imagePath: Value(_normalizeNullable(input.imagePath)),
              isActive: Value(input.isActive),
              hasVariants: Value(input.variants.isNotEmpty),
              createdAt: now,
              updatedAt: now,
              deviceId: Value(deviceId),
              sourceDeviceId: Value(deviceId),
            ),
          );

      await _syncBarcodesAndVariants(
        productId: productId,
        primaryBarcode: cleanBarcode,
        extraBarcodes: input.extraBarcodes,
        variants: input.variants,
        now: now,
        deviceId: deviceId,
      );
    });

    await _auditLogService.log(
      userId: actor.id,
      action: 'CREATE_PRODUCT',
      entityType: 'products',
      entityId: productId,
      details: {'sku': cleanSku, 'name': input.name.trim()},
    );

    return (await getById(productId))!;
  }

  @override
  Future<ProductEntity> update({
    required UserEntity actor,
    required String id,
    required ProductInput input,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    _validateInput(input);

    final existing = await getById(id);
    if (existing == null) {
      throw const NotFoundFailure('Produk tidak ditemukan.');
    }

    final cleanSku = input.sku.trim().toUpperCase();
    final cleanBarcode = _normalizeNullable(input.barcode);

    await _ensureUniqueSkuAndBarcodes(
      excludeProductId: id,
      sku: cleanSku,
      primaryBarcode: cleanBarcode,
      extraBarcodes: input.extraBarcodes,
      variants: input.variants,
    );

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();

    await _db.transaction(() async {
      await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
        ProductsCompanion(
          sku: Value(cleanSku),
          barcode: Value(cleanBarcode),
          name: Value(input.name.trim()),
          categoryId: Value(_normalizeNullable(input.categoryId)),
          unitId: Value(_normalizeNullable(input.unitId)),
          costPrice: Value(input.costPrice),
          sellPrice: Value(input.sellPrice),
          wholesalePrice: Value(input.wholesalePrice),
          stockQty: Value(input.stockQty),
          minStock: Value(input.minStock),
          description: Value(input.description.trim()),
          imagePath: Value(_normalizeNullable(input.imagePath)),
          isActive: Value(input.isActive),
          hasVariants: Value(input.variants.isNotEmpty),
          updatedAt: Value(now),
        ),
      );

      await (_db.delete(_db.productBarcodes)
            ..where((b) => b.productId.equals(id)))
          .go();
      await (_db.delete(_db.productVariants)
            ..where((v) => v.productId.equals(id)))
          .go();

      await _syncBarcodesAndVariants(
        productId: id,
        primaryBarcode: cleanBarcode,
        extraBarcodes: input.extraBarcodes,
        variants: input.variants,
        now: now,
        deviceId: deviceId,
      );
    });

    await _auditLogService.log(
      userId: actor.id,
      action: 'UPDATE_PRODUCT',
      entityType: 'products',
      entityId: id,
      details: {'sku': cleanSku, 'name': input.name.trim()},
    );

    return (await getById(id))!;
  }

  @override
  Future<void> delete({
    required UserEntity actor,
    required String id,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    final now = DateTimeHelper.nowMillis();

    await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
      ProductsCompanion(
        deletedAt: Value(now),
        isActive: const Value(false),
        updatedAt: Value(now),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: 'DELETE_PRODUCT',
      entityType: 'products',
      entityId: id,
    );
  }

  @override
  Future<int> importProducts({
    required UserEntity actor,
    required List<ProductInput> items,
  }) async {
    PermissionGuard.require(actor, PermissionCode.productsManage);
    var count = 0;
    for (final item in items) {
      await create(actor: actor, input: item);
      count++;
    }
    return count;
  }

  @override
  Future<List<ProductEntity>> getAllForExport() {
    return search(limit: 10000);
  }

  void _validateInput(ProductInput input) {
    if (input.sku.trim().isEmpty) {
      throw const ValidationFailure('SKU produk wajib diisi.');
    }
    if (input.name.trim().isEmpty) {
      throw const ValidationFailure('Nama produk wajib diisi.');
    }
    if (input.costPrice < 0 || input.sellPrice < 0 || input.wholesalePrice < 0) {
      throw const ValidationFailure('Harga tidak boleh bernilai negatif.');
    }
    if (input.minStock < 0) {
      throw const ValidationFailure('Stok minimum tidak boleh negatif.');
    }
  }

  Future<void> _ensureUniqueSkuAndBarcodes({
    String? excludeProductId,
    required String sku,
    String? primaryBarcode,
    required List<String> extraBarcodes,
    required List<ProductVariantInput> variants,
  }) async {
    final existingSku = await (_db.select(_db.products)
          ..where((p) {
            final cond = p.sku.equals(sku) & p.deletedAt.isNull();
            return excludeProductId == null
                ? cond
                : cond & p.id.isNotValue(excludeProductId);
          }))
        .getSingleOrNull();
    if (existingSku != null) {
      throw ValidationFailure('SKU "$sku" sudah digunakan produk lain.');
    }

    final allBarcodes = <String>{};
    if (primaryBarcode != null) allBarcodes.add(primaryBarcode);
    for (final b in extraBarcodes) {
      final clean = b.trim();
      if (clean.isNotEmpty) {
        if (!allBarcodes.add(clean)) {
          throw ValidationFailure('Barcode "$clean" duplikat dalam form ini.');
        }
      }
    }

    for (final code in allBarcodes) {
      final existingProd = await (_db.select(_db.products)
            ..where((p) {
              final cond = p.barcode.equals(code) & p.deletedAt.isNull();
              return excludeProductId == null
                  ? cond
                  : cond & p.id.isNotValue(excludeProductId);
            }))
          .getSingleOrNull();
      if (existingProd != null) {
        throw ValidationFailure(
          'Barcode "$code" sudah dipakai oleh ${existingProd.name}.',
        );
      }

      final existingExtra = await (_db.select(_db.productBarcodes)
            ..where((b) {
              final cond = b.barcode.equals(code);
              return excludeProductId == null
                  ? cond
                  : cond & b.productId.isNotValue(excludeProductId);
            }))
          .getSingleOrNull();
      if (existingExtra != null) {
        throw ValidationFailure('Barcode "$code" sudah terdaftar.');
      }
    }

    for (final v in variants) {
      final vSku = v.sku.trim().toUpperCase();
      if (vSku.isEmpty || v.name.trim().isEmpty) {
        throw const ValidationFailure('SKU dan nama varian wajib diisi.');
      }
      final existingVSku = await (_db.select(_db.productVariants)
            ..where((row) {
              final cond = row.sku.equals(vSku) & row.deletedAt.isNull();
              return excludeProductId == null
                  ? cond
                  : cond & row.productId.isNotValue(excludeProductId);
            }))
          .getSingleOrNull();
      if (existingVSku != null) {
        throw ValidationFailure('SKU varian "$vSku" sudah digunakan.');
      }
    }
  }

  Future<void> _syncBarcodesAndVariants({
    required String productId,
    required String? primaryBarcode,
    required List<String> extraBarcodes,
    required List<ProductVariantInput> variants,
    required int now,
    required String deviceId,
  }) async {
    final seen = <String>{};
    if (primaryBarcode != null && seen.add(primaryBarcode)) {
      await _db.into(_db.productBarcodes).insert(
            ProductBarcodesCompanion.insert(
              id: AppUuid.generate(),
              productId: productId,
              barcode: primaryBarcode,
              isPrimary: const Value(true),
              createdAt: now,
            ),
          );
    }

    for (final raw in extraBarcodes) {
      final clean = raw.trim();
      if (clean.isNotEmpty && seen.add(clean)) {
        await _db.into(_db.productBarcodes).insert(
              ProductBarcodesCompanion.insert(
                id: AppUuid.generate(),
                productId: productId,
                barcode: clean,
                isPrimary: const Value(false),
                createdAt: now,
              ),
            );
      }
    }

    for (final v in variants) {
      await _db.into(_db.productVariants).insert(
            ProductVariantsCompanion.insert(
              id: v.id ?? AppUuid.generate(),
              productId: productId,
              sku: v.sku.trim().toUpperCase(),
              barcode: Value(_normalizeNullable(v.barcode)),
              name: v.name.trim(),
              costPrice: Value(v.costPrice),
              sellPrice: Value(v.sellPrice),
              stockQty: Value(v.stockQty),
              isActive: Value(v.isActive),
              createdAt: now,
              updatedAt: now,
              deviceId: Value(deviceId),
              sourceDeviceId: Value(deviceId),
            ),
          );
    }
  }

  Future<List<ProductEntity>> _hydrateProducts(List<ProductRow> rows) async {
    if (rows.isEmpty) return [];
    final productIds = rows.map((r) => r.id).toList();

    final cats = await _db.select(_db.categories).get();
    final catMap = {for (final c in cats) c.id: c.name};

    final unitRows = await _db.select(_db.units).get();
    final unitMap = {for (final u in unitRows) u.id: u.code};

    final variantRows = await (_db.select(_db.productVariants)
          ..where((v) => v.productId.isIn(productIds) & v.deletedAt.isNull()))
        .get();
    final variantsByProduct = <String, List<ProductVariantEntity>>{};
    for (final v in variantRows) {
      variantsByProduct.putIfAbsent(v.productId, () => []).add(
            ProductVariantEntity(
              id: v.id,
              productId: v.productId,
              sku: v.sku,
              barcode: v.barcode,
              name: v.name,
              costPrice: v.costPrice,
              sellPrice: v.sellPrice,
              stockQty: v.stockQty,
              isActive: v.isActive,
            ),
          );
    }

    final barcodeRows = await (_db.select(_db.productBarcodes)
          ..where((b) => b.productId.isIn(productIds)))
        .get();
    final barcodesByProduct = <String, List<ProductBarcodeEntity>>{};
    for (final b in barcodeRows) {
      barcodesByProduct.putIfAbsent(b.productId, () => []).add(
            ProductBarcodeEntity(
              id: b.id,
              productId: b.productId,
              variantId: b.variantId,
              barcode: b.barcode,
              isPrimary: b.isPrimary,
            ),
          );
    }

    return rows.map((r) {
      return ProductEntity(
        id: r.id,
        sku: r.sku,
        barcode: r.barcode,
        name: r.name,
        categoryId: r.categoryId,
        categoryName: r.categoryId != null ? catMap[r.categoryId] : null,
        unitId: r.unitId,
        unitCode: r.unitId != null ? unitMap[r.unitId] : null,
        costPrice: r.costPrice,
        sellPrice: r.sellPrice,
        wholesalePrice: r.wholesalePrice,
        stockQty: r.stockQty,
        minStock: r.minStock,
        description: r.description,
        imagePath: r.imagePath,
        isActive: r.isActive,
        hasVariants: r.hasVariants,
        variants: variantsByProduct[r.id] ?? const [],
        extraBarcodes: barcodesByProduct[r.id] ?? const [],
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
      );
    }).toList();
  }

  String? _normalizeNullable(String? val) {
    if (val == null) return null;
    final trimmed = val.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
