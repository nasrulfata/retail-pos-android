import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/purchases/domain/entities/purchase_entities.dart';
import 'package:retail_pos/features/purchases/domain/repositories/purchase_repository.dart';

class LocalPurchaseRepository implements PurchaseRepository {
  LocalPurchaseRepository({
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
  Future<List<PurchaseEntity>> getPurchases({int limit = 50}) async {
    final rows = await (_db.select(_db.purchases)
          ..where((p) => p.deletedAt.isNull())
          ..orderBy([(p) => OrderingTerm.desc(p.purchasedAt)])
          ..limit(limit))
        .get();
    if (rows.isEmpty) return [];

    final suppliers = await _db.select(_db.suppliers).get();
    final supMap = {for (final s in suppliers) s.id: s.name};

    final purchaseIds = rows.map((r) => r.id).toList();
    final itemRows = await (_db.select(_db.purchaseItems)
          ..where((i) => i.purchaseId.isIn(purchaseIds)))
        .get();

    final itemsByPurchase = <String, List<PurchaseItemInput>>{};
    for (final i in itemRows) {
      itemsByPurchase.putIfAbsent(i.purchaseId, () => []).add(
            PurchaseItemInput(
              productId: i.productId,
              variantId: i.variantId,
              productName: i.productName,
              sku: i.sku,
              qty: i.qty,
              buyPrice: i.buyPrice,
              discountAmount: i.discountAmount,
            ),
          );
    }

    return rows
        .map(
          (r) => PurchaseEntity(
            id: r.id,
            purchaseNumber: r.purchaseNumber,
            supplierId: r.supplierId,
            supplierName: supMap[r.supplierId] ?? 'Supplier',
            userId: r.userId,
            status: r.status,
            subtotal: r.subtotal,
            discountAmount: r.discountAmount,
            totalAmount: r.totalAmount,
            paidAmount: r.paidAmount,
            notes: r.notes,
            purchasedAt: DateTime.fromMillisecondsSinceEpoch(r.purchasedAt),
            items: itemsByPurchase[r.id] ?? const [],
          ),
        )
        .toList();
  }

  @override
  Future<PurchaseEntity> createPurchase({
    required UserEntity actor,
    required String supplierId,
    required List<PurchaseItemInput> items,
    int discountAmount = 0,
    required int paidAmount,
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.purchasesManage);
    if (items.isEmpty) {
      throw const ValidationFailure('Daftar barang pembelian masih kosong.');
    }
    if (discountAmount < 0 || paidAmount < 0) {
      throw const ValidationFailure('Diskon atau pembayaran tidak valid.');
    }

    final supplier = await (_db.select(_db.suppliers)
          ..where((s) => s.id.equals(supplierId) & s.deletedAt.isNull()))
        .getSingleOrNull();
    if (supplier == null) {
      throw const NotFoundFailure('Supplier tidak ditemukan.');
    }

    final subtotal = items.fold<int>(0, (sum, i) => sum + i.lineTotal);
    final totalAmount = (subtotal - discountAmount).clamp(0, subtotal);

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();
    final purchaseNumber = await _generatePurchaseNumber();
    final status = paidAmount >= totalAmount ? 'paid' : 'partial';

    await _db.transaction(() async {
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: id,
              purchaseNumber: purchaseNumber,
              supplierId: supplierId,
              userId: actor.id,
              status: status,
              subtotal: Value(subtotal),
              discountAmount: Value(discountAmount),
              totalAmount: Value(totalAmount),
              paidAmount: Value(paidAmount),
              notes: Value(notes.trim()),
              purchasedAt: now,
              createdAt: now,
              updatedAt: now,
              deviceId: Value(deviceId),
              sourceDeviceId: Value(deviceId),
            ),
          );

      for (final item in items) {
        if (item.qty <= 0) {
          throw ValidationFailure('Jumlah "${item.productName}" harus > 0.');
        }

        final product = await (_db.select(_db.products)
              ..where(
                (p) => p.id.equals(item.productId) & p.deletedAt.isNull(),
              ))
            .getSingleOrNull();
        if (product == null) {
          throw NotFoundFailure('Produk "${item.productName}" tidak ditemukan.');
        }

        await _db.into(_db.purchaseItems).insert(
              PurchaseItemsCompanion.insert(
                id: AppUuid.generate(),
                purchaseId: id,
                productId: product.id,
                variantId: Value(item.variantId),
                productName: item.productName,
                sku: item.sku,
                qty: item.qty,
                buyPrice: item.buyPrice,
                discountAmount: Value(item.discountAmount),
                lineTotal: item.lineTotal,
              ),
            );

        double stockBefore = product.stockQty;
        double stockAfter = stockBefore + item.qty;

        if (item.variantId != null) {
          final variant = await (_db.select(_db.productVariants)
                ..where((v) => v.id.equals(item.variantId!)))
              .getSingleOrNull();
          if (variant == null) {
            throw NotFoundFailure(
              'Varian "${item.productName}" tidak ditemukan.',
            );
          }
          stockBefore = variant.stockQty;
          stockAfter = stockBefore + item.qty;
          final newCost = PurchaseEntity.calculateMovingWeightedAverageCost(
            oldStock: stockBefore,
            oldCost: variant.costPrice,
            addedQty: item.qty,
            newUnitCost: item.netUnitCost,
          );
          await (_db.update(_db.productVariants)
                ..where((v) => v.id.equals(variant.id)))
              .write(
            ProductVariantsCompanion(
              stockQty: Value(stockAfter),
              costPrice: Value(newCost),
              updatedAt: Value(now),
            ),
          );
        } else {
          final newCost = PurchaseEntity.calculateMovingWeightedAverageCost(
            oldStock: stockBefore,
            oldCost: product.costPrice,
            addedQty: item.qty,
            newUnitCost: item.netUnitCost,
          );
          await (_db.update(_db.products)
                ..where((p) => p.id.equals(product.id)))
              .write(
            ProductsCompanion(
              stockQty: Value(stockAfter),
              costPrice: Value(newCost),
              updatedAt: Value(now),
            ),
          );
        }

        await _db.into(_db.stockMovements).insert(
              StockMovementsCompanion.insert(
                id: AppUuid.generate(),
                productId: product.id,
                variantId: Value(item.variantId),
                movementType: 'purchase',
                referenceType: 'purchases',
                referenceId: id,
                qtyChange: item.qty,
                stockBefore: stockBefore,
                stockAfter: stockAfter,
                costPrice: Value(item.netUnitCost),
                notes: Value('Pembelian $purchaseNumber (${supplier.name})'),
                userId: actor.id,
                createdAt: now,
              ),
            );
      }

      await _auditLogService.log(
        userId: actor.id,
        action: 'CREATE_PURCHASE',
        entityType: 'purchases',
        entityId: id,
        details: {
          'purchase_number': purchaseNumber,
          'supplier_id': supplierId,
          'total_amount': totalAmount,
        },
      );
    });

    final all = await getPurchases(limit: 1);
    return all.firstWhere((p) => p.id == id);
  }

  Future<String> _generatePurchaseNumber() async {
    final datePart = DateFormat('yyyyMMdd').format(DateTime.now());
    final prefix = 'PO-$datePart-';
    final existing = await (_db.select(_db.purchases)
          ..where((p) => p.purchaseNumber.like('$prefix%')))
        .get();
    var maxSeq = 0;
    for (final r in existing) {
      final seq = int.tryParse(r.purchaseNumber.replaceFirst(prefix, '')) ?? 0;
      if (seq > maxSeq) maxSeq = seq;
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(4, '0')}';
  }
}
