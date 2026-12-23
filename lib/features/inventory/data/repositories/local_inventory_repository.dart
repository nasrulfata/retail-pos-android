import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/inventory/domain/entities/inventory_entities.dart';
import 'package:retail_pos/features/inventory/domain/repositories/inventory_repository.dart';

class LocalInventoryRepository implements InventoryRepository {
  LocalInventoryRepository({
    required AppDatabase db,
    required AuditLogService auditLogService,
  })  : _db = db,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final AuditLogService _auditLogService;

  @override
  Future<List<StockMovementEntity>> getMovements({
    String? productId,
    int limit = 100,
  }) async {
    final query = _db.select(_db.stockMovements)
      ..orderBy([(m) => OrderingTerm.desc(m.createdAt)])
      ..limit(limit);
    if (productId != null && productId.isNotEmpty) {
      query.where((m) => m.productId.equals(productId));
    }

    final rows = await query.get();
    final products = await _db.select(_db.products).get();
    final prodMap = {for (final p in products) p.id: p.name};

    return rows
        .map(
          (r) => StockMovementEntity(
            id: r.id,
            productId: r.productId,
            productName: prodMap[r.productId] ?? 'Produk',
            variantId: r.variantId,
            movementType: r.movementType,
            referenceType: r.referenceType,
            referenceId: r.referenceId,
            qtyChange: r.qtyChange,
            stockBefore: r.stockBefore,
            stockAfter: r.stockAfter,
            costPrice: r.costPrice,
            notes: r.notes,
            userId: r.userId,
            createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
          ),
        )
        .toList();
  }

  @override
  Future<void> adjustStock({
    required UserEntity actor,
    required String productId,
    required double qtyChange,
    required String notes,
  }) async {
    PermissionGuard.require(actor, PermissionCode.inventoryAdjust);
    if (qtyChange == 0) {
      throw const ValidationFailure('Perubahan stok tidak boleh 0.');
    }
    if (notes.trim().isEmpty) {
      throw const ValidationFailure('Alasan penyesuaian stok wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();
    final movementId = AppUuid.generate();

    await _db.transaction(() async {
      final product = await (_db.select(_db.products)
            ..where((p) => p.id.equals(productId) & p.deletedAt.isNull()))
          .getSingleOrNull();
      if (product == null) {
        throw const NotFoundFailure('Produk tidak ditemukan.');
      }

      final stockBefore = product.stockQty;
      final stockAfter = stockBefore + qtyChange;
      if (stockAfter < 0) {
        throw ValidationFailure(
          'Stok akhir "${product.name}" tidak boleh negatif (saat ini $stockBefore).',
        );
      }

      await (_db.update(_db.products)..where((p) => p.id.equals(productId)))
          .write(
        ProductsCompanion(
          stockQty: Value(stockAfter),
          updatedAt: Value(now),
        ),
      );

      await _db.into(_db.stockMovements).insert(
            StockMovementsCompanion.insert(
              id: movementId,
              productId: productId,
              movementType: 'adjustment',
              referenceType: 'stock_adjustments',
              referenceId: movementId,
              qtyChange: qtyChange,
              stockBefore: stockBefore,
              stockAfter: stockAfter,
              costPrice: Value(product.costPrice),
              notes: Value(notes.trim()),
              userId: actor.id,
              createdAt: now,
            ),
          );

      await _auditLogService.log(
        userId: actor.id,
        action: 'ADJUST_STOCK',
        entityType: 'products',
        entityId: productId,
        details: {
          'qty_change': qtyChange,
          'stock_before': stockBefore,
          'stock_after': stockAfter,
          'notes': notes.trim(),
        },
      );
    });
  }

  @override
  Future<List<StockOpnameEntity>> getOpnames({int limit = 50}) async {
    final rows = await (_db.select(_db.stockOpnames)
          ..orderBy([(o) => OrderingTerm.desc(o.opnameAt)])
          ..limit(limit))
        .get();
    if (rows.isEmpty) return [];

    final items = await _db.select(_db.stockOpnameItems).get();
    final countMap = <String, int>{};
    for (final i in items) {
      countMap[i.opnameId] = (countMap[i.opnameId] ?? 0) + 1;
    }

    return rows
        .map(
          (r) => StockOpnameEntity(
            id: r.id,
            opnameNumber: r.opnameNumber,
            userId: r.userId,
            status: r.status,
            notes: r.notes,
            opnameAt: DateTime.fromMillisecondsSinceEpoch(r.opnameAt),
            itemsCount: countMap[r.id] ?? 0,
          ),
        )
        .toList();
  }

  @override
  Future<StockOpnameEntity> createOpname({
    required UserEntity actor,
    required List<StockOpnameItemInput> items,
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.inventoryAdjust);
    if (items.isEmpty) {
      throw const ValidationFailure('Item stock opname masih kosong.');
    }

    final now = DateTimeHelper.nowMillis();
    final opnameId = AppUuid.generate();
    final opnameNumber = await _generateOpnameNumber();

    await _db.transaction(() async {
      await _db.into(_db.stockOpnames).insert(
            StockOpnamesCompanion.insert(
              id: opnameId,
              opnameNumber: opnameNumber,
              userId: actor.id,
              status: 'completed',
              notes: Value(notes.trim()),
              opnameAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      for (final item in items) {
        if (item.physicalQty < 0) {
          throw ValidationFailure(
            'Stok fisik "${item.productName}" tidak boleh negatif.',
          );
        }

        final product = await (_db.select(_db.products)
              ..where(
                (p) => p.id.equals(item.productId) & p.deletedAt.isNull(),
              ))
            .getSingleOrNull();
        if (product == null) {
          throw NotFoundFailure('Produk "${item.productName}" tidak ditemukan.');
        }

        final systemQty = product.stockQty;
        final diff = item.physicalQty - systemQty;

        await _db.into(_db.stockOpnameItems).insert(
              StockOpnameItemsCompanion.insert(
                id: AppUuid.generate(),
                opnameId: opnameId,
                productId: product.id,
                systemQty: systemQty,
                physicalQty: item.physicalQty,
                differenceQty: diff,
                notes: Value(item.notes.trim()),
              ),
            );

        if (diff != 0) {
          await (_db.update(_db.products)
                ..where((p) => p.id.equals(product.id)))
              .write(
            ProductsCompanion(
              stockQty: Value(item.physicalQty),
              updatedAt: Value(now),
            ),
          );

          await _db.into(_db.stockMovements).insert(
                StockMovementsCompanion.insert(
                  id: AppUuid.generate(),
                  productId: product.id,
                  movementType: 'opname',
                  referenceType: 'stock_opnames',
                  referenceId: opnameId,
                  qtyChange: diff,
                  stockBefore: systemQty,
                  stockAfter: item.physicalQty,
                  costPrice: Value(product.costPrice),
                  notes: Value('Stock Opname $opnameNumber'),
                  userId: actor.id,
                  createdAt: now,
                ),
              );
        }
      }

      await _auditLogService.log(
        userId: actor.id,
        action: 'CREATE_STOCK_OPNAME',
        entityType: 'stock_opnames',
        entityId: opnameId,
        details: {'opname_number': opnameNumber, 'items_count': items.length},
      );
    });

    final all = await getOpnames(limit: 5);
    return all.firstWhere((o) => o.id == opnameId);
  }

  Future<String> _generateOpnameNumber() async {
    final datePart = DateFormat('yyyyMMdd').format(DateTime.now());
    final prefix = 'OPN-$datePart-';
    final existing = await (_db.select(_db.stockOpnames)
          ..where((o) => o.opnameNumber.like('$prefix%')))
        .get();
    var maxSeq = 0;
    for (final r in existing) {
      final seq = int.tryParse(r.opnameNumber.replaceFirst(prefix, '')) ?? 0;
      if (seq > maxSeq) maxSeq = seq;
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(4, '0')}';
  }
}
