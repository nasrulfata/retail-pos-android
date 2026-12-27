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
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/returns/domain/repositories/return_repository.dart';

class LocalReturnRepository implements ReturnRepository {
  LocalReturnRepository({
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
  Future<List<ReturnableSaleItem>> getReturnableItemsForSale(
    String saleId,
  ) async {
    final sale = await (_db.select(_db.sales)
          ..where((s) => s.id.equals(saleId) & s.deletedAt.isNull()))
        .getSingleOrNull();
    if (sale == null) {
      throw const NotFoundFailure('Transaksi penjualan tidak ditemukan.');
    }
    if (sale.status != 'completed') {
      throw const ValidationFailure(
        'Hanya transaksi selesai (completed) yang dapat diretur.',
      );
    }

    final saleItems = await (_db.select(_db.saleItems)
          ..where((i) => i.saleId.equals(saleId)))
        .get();

    final existingReturns = await (_db.select(_db.returns)
          ..where((r) => r.saleId.equals(saleId) & r.deletedAt.isNull()))
        .get();
    final returnIds = existingReturns.map((r) => r.id).toList();

    final returnedQtyMap = <String, double>{};
    if (returnIds.isNotEmpty) {
      final retItems = await (_db.select(_db.returnItems)
            ..where((ri) => ri.returnId.isIn(returnIds)))
          .get();
      for (final ri in retItems) {
        returnedQtyMap[ri.saleItemId] =
            (returnedQtyMap[ri.saleItemId] ?? 0) + ri.qty;
      }
    }

    return saleItems
        .map(
          (i) => ReturnableSaleItem(
            saleItemId: i.id,
            productId: i.productId,
            variantId: i.variantId,
            productName: i.productName,
            sku: i.sku,
            sellPrice: i.sellPrice,
            purchasedQty: i.qty,
            alreadyReturnedQty: returnedQtyMap[i.id] ?? 0,
            lineTotal: i.lineTotal,
          ),
        )
        .toList();
  }

  @override
  Future<SalesReturnEntity> createReturn({
    required UserEntity actor,
    required String saleId,
    required List<ReturnItemInput> items,
    required String reason,
    required String refundMethod,
  }) async {
    PermissionGuard.require(actor, PermissionCode.returnsManage);
    if (items.isEmpty) {
      throw const ValidationFailure('Pilih minimal 1 item untuk diretur.');
    }
    if (reason.trim().isEmpty) {
      throw const ValidationFailure('Alasan retur wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final returnId = AppUuid.generate();
    final returnNumber = await _generateReturnNumber();

    late String invoiceNumber;
    var totalRefund = 0;

    await _db.transaction(() async {
      final sale = await (_db.select(_db.sales)
            ..where((s) => s.id.equals(saleId) & s.deletedAt.isNull()))
          .getSingleOrNull();
      if (sale == null || sale.status != 'completed') {
        throw const ValidationFailure('Transaksi tidak valid untuk retur.');
      }
      invoiceNumber = sale.invoiceNumber;

      final returnable = await getReturnableItemsForSale(saleId);
      final returnableMap = {for (final r in returnable) r.saleItemId: r};

      for (final item in items) {
        if (item.qty <= 0) {
          throw const ValidationFailure('Jumlah retur harus lebih dari 0.');
        }
        final target = returnableMap[item.saleItemId];
        if (target == null) {
          throw const NotFoundFailure('Item transaksi tidak ditemukan.');
        }
        if (item.qty > target.remainingQty) {
          throw ValidationFailure(
            'Jumlah retur "${target.productName}" (${item.qty}) melebihi sisa yang bisa diretur (${target.remainingQty}).',
          );
        }
        totalRefund += item.refundAmount;
      }

      await _db.into(_db.returns).insert(
            ReturnsCompanion.insert(
              id: returnId,
              returnNumber: returnNumber,
              saleId: saleId,
              userId: actor.id,
              reason: reason.trim(),
              refundAmount: totalRefund,
              refundMethod: refundMethod,
              returnedAt: now,
              createdAt: now,
              updatedAt: now,
              deviceId: Value(deviceId),
              sourceDeviceId: Value(deviceId),
            ),
          );

      for (final item in items) {
        final restock = item.shouldRestock;
        await _db.into(_db.returnItems).insert(
              ReturnItemsCompanion.insert(
                id: AppUuid.generate(),
                returnId: returnId,
                saleItemId: item.saleItemId,
                productId: item.productId,
                qty: item.qty,
                condition: item.condition,
                restocked: Value(restock),
                refundAmount: item.refundAmount,
              ),
            );

        if (restock) {
          final product = await (_db.select(_db.products)
                ..where((p) => p.id.equals(item.productId)))
              .getSingle();
          final stockBefore = product.stockQty;
          final stockAfter = stockBefore + item.qty;

          await (_db.update(_db.products)
                ..where((p) => p.id.equals(product.id)))
              .write(
            ProductsCompanion(
              stockQty: Value(stockAfter),
              updatedAt: Value(now),
            ),
          );

          await _db.into(_db.stockMovements).insert(
                StockMovementsCompanion.insert(
                  id: AppUuid.generate(),
                  productId: product.id,
                  variantId: Value(item.variantId),
                  movementType: 'return_in',
                  referenceType: 'returns',
                  referenceId: returnId,
                  qtyChange: item.qty,
                  stockBefore: stockBefore,
                  stockAfter: stockAfter,
                  costPrice: Value(product.costPrice),
                  notes: Value('Retur $returnNumber ($invoiceNumber)'),
                  userId: actor.id,
                  createdAt: now,
                ),
              );
        }
      }

      // Update invoice_status on sales based on remaining unreturned qty
      final updatedReturnable = await getReturnableItemsForSale(saleId);
      final allReturned = updatedReturnable.every((r) => r.remainingQty <= 0);
      await (_db.update(_db.sales)..where((s) => s.id.equals(saleId))).write(
        SalesCompanion(
          invoiceStatus:
              Value(allReturned ? 'returned_full' : 'returned_partial'),
          updatedAt: Value(now),
        ),
      );

      await _auditLogService.log(
        userId: actor.id,
        action: 'CREATE_RETURN',
        entityType: 'returns',
        entityId: returnId,
        details: {
          'return_number': returnNumber,
          'sale_id': saleId,
          'refund_amount': totalRefund,
        },
      );
    });

    return SalesReturnEntity(
      id: returnId,
      returnNumber: returnNumber,
      saleId: saleId,
      invoiceNumber: invoiceNumber,
      userId: actor.id,
      reason: reason.trim(),
      refundAmount: totalRefund,
      refundMethod: refundMethod,
      returnedAt: DateTime.fromMillisecondsSinceEpoch(now),
    );
  }

  @override
  Future<void> voidSale({
    required UserEntity actor,
    required String saleId,
    required String reason,
  }) async {
    PermissionGuard.require(actor, PermissionCode.posVoid);
    if (reason.trim().isEmpty) {
      throw const ValidationFailure('Alasan void wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();

    await _db.transaction(() async {
      final sale = await (_db.select(_db.sales)
            ..where((s) => s.id.equals(saleId) & s.deletedAt.isNull()))
          .getSingleOrNull();
      if (sale == null) {
        throw const NotFoundFailure('Transaksi tidak ditemukan.');
      }
      if (sale.status != 'completed') {
        throw const ValidationFailure(
          'Hanya transaksi selesai yang dapat di-void.',
        );
      }

      final existingRet = await (_db.select(_db.returns)
            ..where((r) => r.saleId.equals(saleId) & r.deletedAt.isNull()))
          .get();
      if (existingRet.isNotEmpty) {
        throw const ValidationFailure(
          'Transaksi yang sudah memiliki retur tidak dapat di-void.',
        );
      }

      await (_db.update(_db.sales)..where((s) => s.id.equals(saleId))).write(
        SalesCompanion(
          status: const Value('voided'),
          invoiceStatus: const Value('voided'),
          notes: Value(
            '${sale.notes.isEmpty ? '' : '${sale.notes} | '}VOID: ${reason.trim()}',
          ),
          updatedAt: Value(now),
        ),
      );

      final saleItems = await (_db.select(_db.saleItems)
            ..where((i) => i.saleId.equals(saleId)))
          .get();

      for (final item in saleItems) {
        if (item.variantId != null) {
          final variant = await (_db.select(_db.productVariants)
                ..where((v) => v.id.equals(item.variantId!)))
              .getSingleOrNull();
          if (variant != null) {
            final before = variant.stockQty;
            final after = before + item.qty;
            await (_db.update(_db.productVariants)
                  ..where((v) => v.id.equals(variant.id)))
                .write(
              ProductVariantsCompanion(
                stockQty: Value(after),
                updatedAt: Value(now),
              ),
            );
            await _db.into(_db.stockMovements).insert(
                  StockMovementsCompanion.insert(
                    id: AppUuid.generate(),
                    productId: item.productId,
                    variantId: Value(item.variantId),
                    movementType: 'void_reversal',
                    referenceType: 'sales',
                    referenceId: saleId,
                    qtyChange: item.qty,
                    stockBefore: before,
                    stockAfter: after,
                    costPrice: Value(item.costPrice),
                    notes: Value('Void ${sale.invoiceNumber}'),
                    userId: actor.id,
                    createdAt: now,
                  ),
                );
          }
        } else {
          final product = await (_db.select(_db.products)
                ..where((p) => p.id.equals(item.productId)))
              .getSingleOrNull();
          if (product != null) {
            final before = product.stockQty;
            final after = before + item.qty;
            await (_db.update(_db.products)
                  ..where((p) => p.id.equals(product.id)))
                .write(
              ProductsCompanion(
                stockQty: Value(after),
                updatedAt: Value(now),
              ),
            );
            await _db.into(_db.stockMovements).insert(
                  StockMovementsCompanion.insert(
                    id: AppUuid.generate(),
                    productId: product.id,
                    movementType: 'void_reversal',
                    referenceType: 'sales',
                    referenceId: saleId,
                    qtyChange: item.qty,
                    stockBefore: before,
                    stockAfter: after,
                    costPrice: Value(item.costPrice),
                    notes: Value('Void ${sale.invoiceNumber}'),
                    userId: actor.id,
                    createdAt: now,
                  ),
                );
          }
        }
      }

      // Update invoice_status on sales based on remaining unreturned qty
      final updatedReturnable = await getReturnableItemsForSale(saleId);
      final allReturned = updatedReturnable.every((r) => r.remainingQty <= 0);
      await (_db.update(_db.sales)..where((s) => s.id.equals(saleId))).write(
        SalesCompanion(
          invoiceStatus:
              Value(allReturned ? 'returned_full' : 'returned_partial'),
          updatedAt: Value(now),
        ),
      );

      await _auditLogService.log(
        userId: actor.id,
        action: 'VOID_SALE',
        entityType: 'sales',
        entityId: saleId,
        details: {
          'invoice_number': sale.invoiceNumber,
          'reason': reason.trim(),
        },
      );
    });
  }

  @override
  Future<List<SalesReturnEntity>> getReturns({int limit = 50}) async {
    final rows = await (_db.select(_db.returns)
          ..where((r) => r.deletedAt.isNull())
          ..orderBy([(r) => OrderingTerm.desc(r.returnedAt)])
          ..limit(limit))
        .get();
    if (rows.isEmpty) return [];

    final saleIds = rows.map((r) => r.saleId).toSet().toList();
    final sales = await (_db.select(_db.sales)
          ..where((s) => s.id.isIn(saleIds)))
        .get();
    final invMap = {for (final s in sales) s.id: s.invoiceNumber};

    return rows
        .map(
          (r) => SalesReturnEntity(
            id: r.id,
            returnNumber: r.returnNumber,
            saleId: r.saleId,
            invoiceNumber: invMap[r.saleId] ?? '-',
            userId: r.userId,
            reason: r.reason,
            refundAmount: r.refundAmount,
            refundMethod: r.refundMethod,
            returnedAt: DateTime.fromMillisecondsSinceEpoch(r.returnedAt),
          ),
        )
        .toList();
  }

  Future<String> _generateReturnNumber() async {
    final datePart = DateFormat('yyyyMMdd').format(DateTime.now());
    final prefix = 'RET-$datePart-';
    final existing = await (_db.select(_db.returns)
          ..where((r) => r.returnNumber.like('$prefix%')))
        .get();
    var maxSeq = 0;
    for (final r in existing) {
      final seq = int.tryParse(r.returnNumber.replaceFirst(prefix, '')) ?? 0;
      if (seq > maxSeq) maxSeq = seq;
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(4, '0')}';
  }
}
