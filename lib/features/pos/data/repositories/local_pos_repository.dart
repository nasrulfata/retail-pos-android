import 'dart:convert';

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
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/pos/domain/repositories/pos_repository.dart';

class LocalPosRepository implements PosRepository {
  LocalPosRepository({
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
  Future<String> generateInvoiceNumber() async {
    final now = DateTime.now();
    final yearMonth = DateFormat('yyyy/MM').format(now);
    final prefix = 'INV/$yearMonth/';

    final existing = await (_db.select(_db.sales)
          ..where((s) => s.invoiceNumber.like('$prefix%')))
        .get();

    var maxSeq = 0;
    for (final row in existing) {
      final suffix = row.invoiceNumber.replaceFirst(prefix, '');
      final seq = int.tryParse(suffix) ?? 0;
      if (seq > maxSeq) maxSeq = seq;
    }
    final nextSeq = (maxSeq + 1).toString().padLeft(6, '0');
    return '$prefix$nextSeq';
  }

  @override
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
  }) async {
    PermissionGuard.require(actor, PermissionCode.posAccess);

    if (items.isEmpty) {
      throw const ValidationFailure('Keranjang belanja masih kosong.');
    }
    if (payments.isEmpty) {
      throw const ValidationFailure('Metode pembayaran wajib dipilih.');
    }
    if (transactionDiscount > 0) {
      PermissionGuard.require(actor, PermissionCode.posDiscount);
    }

    final totals = PosTotals.calculate(
      items: items,
      transactionDiscount: transactionDiscount,
      taxAmount: taxAmount,
      extraFee: extraFee,
      payments: payments,
    );

    if (totals.totalPaid < totals.grandTotal) {
      throw const ValidationFailure('Jumlah pembayaran kurang dari total.');
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final saleId = resumeSaleId ?? AppUuid.generate();

    await _db.transaction(() async {
      final invoiceNumber = await generateInvoiceNumber();

      // 1. Validate active open shift
      final shift = await (_db.select(_db.cashShifts)
            ..where((s) => s.id.equals(shiftId)))
          .getSingleOrNull();
      if (shift == null || shift.status != 'open') {
        throw const ValidationFailure(
          'Shift kasir tidak aktif. Buka shift terlebih dahulu.',
        );
      }

      // 2. Read store & payment settings snapshot
      final storeSetting = await (_db.select(_db.storeSettings)
            ..where((s) => s.id.equals(AppConstants.defaultStoreId)))
          .getSingleOrNull();
      final allowNegativeStock = storeSetting?.allowNegativeStock ?? false;

      final appRows = await _db.select(_db.appSettings).get();
      final appMap = {for (final r in appRows) r.key: r.value};

      final storeSnapshot = jsonEncode({
        'store_name': storeSetting?.storeName ?? AppConstants.appName,
        'address': storeSetting?.address ?? '',
        'phone': storeSetting?.phone ?? '',
        'email': appMap['store_email'] ?? '',
        'logo_path': storeSetting?.logoPath,
        'receipt_footer':
            storeSetting?.receiptFooter ?? 'Terima kasih\nSelamat berbelanja',
      });

      String bankName = appMap['payment_bank_name'] ?? '';
      String bankHolder = appMap['payment_bank_holder'] ?? '';
      String bankNumber = (appMap['payment_bank_number'] ?? '').isNotEmpty
          ? appMap['payment_bank_number']!
          : (appMap['payment_bank_account'] ?? '');
      String qrisLabel = appMap['payment_qris_label'] ?? '';
      String qrisNote = appMap['payment_qris_note'] ?? '';
      String qrisImagePath = appMap['payment_qris_image_path'] ?? '';

      String? chosenBankId;
      String? chosenQrisId;
      for (final p in payments) {
        if (p.bankAccountId != null && chosenBankId == null) {
          chosenBankId = p.bankAccountId;
        }
        if (p.qrisConfigId != null && chosenQrisId == null) {
          chosenQrisId = p.qrisConfigId;
        }
      }

      PaymentBankAccountRow? bankRow;
      if (chosenBankId != null) {
        bankRow = await (_db.select(_db.paymentBankAccounts)
              ..where((b) => b.id.equals(chosenBankId!)))
            .getSingleOrNull();
      }
      bankRow ??= await (_db.select(_db.paymentBankAccounts)
            ..where(
              (b) => b.isActive.equals(true) & b.isDefault.equals(true),
            )
            ..limit(1))
          .getSingleOrNull();
      if (bankRow != null) {
        bankName = bankRow.bankName;
        bankHolder = bankRow.accountHolder;
        bankNumber = bankRow.accountNumber;
      }

      PaymentQrisRow? qrisRow;
      if (chosenQrisId != null) {
        qrisRow = await (_db.select(_db.paymentQrisConfigs)
              ..where((q) => q.id.equals(chosenQrisId!)))
            .getSingleOrNull();
      }
      qrisRow ??= await (_db.select(_db.paymentQrisConfigs)
            ..where(
              (q) => q.isActive.equals(true) & q.isDefault.equals(true),
            )
            ..limit(1))
          .getSingleOrNull();
      if (qrisRow != null) {
        qrisLabel = qrisRow.merchantName;
        qrisNote = qrisRow.description;
        qrisImagePath = qrisRow.imagePath ?? '';
      }

      final paymentInfoSnapshot = jsonEncode({
        'bank_name': bankName,
        'bank_holder': bankHolder,
        'bank_number': bankNumber,
        'qris_label': qrisLabel,
        'qris_note': qrisNote,
        'qris_image_path': qrisImagePath,
      });

      CustomerRow? customerRow;
      if (customerId != null) {
        customerRow = await (_db.select(_db.customers)
              ..where((c) => c.id.equals(customerId)))
            .getSingleOrNull();
      }
      final customerSnapshot = jsonEncode({
        'name': customerRow?.name ?? 'Pelanggan Umum',
        'phone': customerRow?.phone ?? '',
        'address': customerRow?.address ?? '',
      });

      final invoiceStatus = totals.totalPaid >= totals.grandTotal
          ? 'paid'
          : (totals.totalPaid > 0 ? 'partial' : 'unpaid');

      // 3. Upsert or insert sales header
      if (resumeSaleId != null) {
        await (_db.delete(_db.saleItems)
              ..where((i) => i.saleId.equals(resumeSaleId)))
            .go();
        await (_db.delete(_db.salePayments)
              ..where((p) => p.saleId.equals(resumeSaleId)))
            .go();

        await (_db.update(_db.sales)..where((s) => s.id.equals(resumeSaleId)))
            .write(
          SalesCompanion(
            invoiceNumber: Value(invoiceNumber),
            shiftId: Value(shiftId),
            cashierId: Value(actor.id),
            customerId: Value(customerId),
            status: const Value('completed'),
            subtotal: Value(totals.subtotal),
            discountAmount: Value(totals.itemDiscounts + transactionDiscount),
            taxAmount: Value(totals.taxAmount),
            extraFee: Value(extraFee),
            totalAmount: Value(totals.grandTotal),
            paidAmount: Value(totals.totalPaid),
            changeAmount: Value(totals.changeAmount),
            notes: Value(notes.trim()),
            completedAt: Value(now),
            invoiceGeneratedAt: Value(now),
            invoiceStatus: Value(invoiceStatus),
            storeSnapshotJson: Value(storeSnapshot),
            paymentInfoSnapshotJson: Value(paymentInfoSnapshot),
            customerSnapshotJson: Value(customerSnapshot),
            cashierNameSnapshot: Value(actor.fullName),
            updatedAt: Value(now),
          ),
        );
      } else {
        await _db.into(_db.sales).insert(
              SalesCompanion.insert(
                id: saleId,
                invoiceNumber: invoiceNumber,
                shiftId: Value(shiftId),
                cashierId: actor.id,
                customerId: Value(customerId),
                status: 'completed',
                subtotal: Value(totals.subtotal),
                discountAmount:
                    Value(totals.itemDiscounts + transactionDiscount),
                taxAmount: Value(totals.taxAmount),
                extraFee: Value(extraFee),
                totalAmount: Value(totals.grandTotal),
                paidAmount: Value(totals.totalPaid),
                changeAmount: Value(totals.changeAmount),
                notes: Value(notes.trim()),
                completedAt: Value(now),
                invoiceGeneratedAt: Value(now),
                invoiceStatus: Value(invoiceStatus),
                storeSnapshotJson: Value(storeSnapshot),
                paymentInfoSnapshotJson: Value(paymentInfoSnapshot),
                customerSnapshotJson: Value(customerSnapshot),
                cashierNameSnapshot: Value(actor.fullName),
                createdAt: now,
                updatedAt: now,
                deviceId: Value(deviceId),
                sourceDeviceId: Value(deviceId),
              ),
            );
      }

      // 4. Insert sale_items (snapshot), deduct stock, and log stock_movements
      for (final item in items) {
        if (item.qty <= 0) {
          throw ValidationFailure('Jumlah "${item.productName}" harus > 0.');
        }

        final productRow = await (_db.select(_db.products)
              ..where(
                (p) => p.id.equals(item.productId) & p.deletedAt.isNull(),
              ))
            .getSingleOrNull();
        if (productRow == null) {
          throw NotFoundFailure('Produk "${item.productName}" tidak ditemukan.');
        }
        if (!productRow.isActive) {
          throw ValidationFailure(
            'Produk "${productRow.name}" nonaktif dan tidak boleh dijual.',
          );
        }

        double stockBefore = productRow.stockQty;
        double stockAfter = stockBefore - item.qty;

        if (item.variantId != null) {
          final variantRow = await (_db.select(_db.productVariants)
                ..where(
                  (v) =>
                      v.id.equals(item.variantId!) & v.deletedAt.isNull(),
                ))
              .getSingleOrNull();
          if (variantRow == null || !variantRow.isActive) {
            throw ValidationFailure(
              'Varian "${item.productName}" tidak aktif atau tidak ditemukan.',
            );
          }
          stockBefore = variantRow.stockQty;
          stockAfter = stockBefore - item.qty;
          if (!allowNegativeStock && stockAfter < 0) {
            throw ValidationFailure(
              'Stok "${productRow.name} (${variantRow.name})" tidak mencukupi (sisa $stockBefore).',
            );
          }
          await (_db.update(_db.productVariants)
                ..where((v) => v.id.equals(variantRow.id)))
              .write(
            ProductVariantsCompanion(
              stockQty: Value(stockAfter),
              updatedAt: Value(now),
            ),
          );
        } else {
          if (!allowNegativeStock && stockAfter < 0) {
            throw ValidationFailure(
              'Stok "${productRow.name}" tidak mencukupi (sisa $stockBefore).',
            );
          }
          await (_db.update(_db.products)
                ..where((p) => p.id.equals(productRow.id)))
              .write(
            ProductsCompanion(
              stockQty: Value(stockAfter),
              updatedAt: Value(now),
            ),
          );
        }

        await _db.into(_db.saleItems).insert(
              SaleItemsCompanion.insert(
                id: AppUuid.generate(),
                saleId: saleId,
                productId: productRow.id,
                variantId: Value(item.variantId),
                productName: item.productName,
                sku: item.sku,
                barcode: Value(item.barcode),
                sellPrice: item.sellPrice,
                costPrice: item.costPrice,
                qty: item.qty,
                discountAmount: Value(item.discountAmount),
                taxAmount: Value(item.taxAmount),
                lineTotal: item.lineTotal,
              ),
            );

        await _db.into(_db.stockMovements).insert(
              StockMovementsCompanion.insert(
                id: AppUuid.generate(),
                productId: productRow.id,
                variantId: Value(item.variantId),
                movementType: 'sale',
                referenceType: 'sales',
                referenceId: saleId,
                qtyChange: -item.qty,
                stockBefore: stockBefore,
                stockAfter: stockAfter,
                costPrice: Value(item.costPrice),
                notes: Value('Penjualan $invoiceNumber'),
                userId: actor.id,
                createdAt: now,
              ),
            );
      }

      // 5. Insert payments
      for (final payment in payments) {
        if (payment.amount <= 0) continue;
        await _db.into(_db.salePayments).insert(
              SalePaymentsCompanion.insert(
                id: AppUuid.generate(),
                saleId: saleId,
                method: payment.method.code,
                amount: payment.amount,
                referenceNo: Value(payment.referenceNo.trim()),
                paidAt: now,
              ),
            );
      }

      // 6. Audit log inside transaction
      await _auditLogService.log(
        userId: actor.id,
        action: 'CREATE_SALE',
        entityType: 'sales',
        entityId: saleId,
        details: {
          'invoice_number': invoiceNumber,
          'total_amount': totals.grandTotal,
          'items_count': items.length,
        },
      );
    });

    return (await getSaleById(saleId))!;
  }

  @override
  Future<SaleEntity> saveHeldOrDraft({
    required UserEntity actor,
    String? shiftId,
    String? customerId,
    required List<CartItem> items,
    required String status,
    int transactionDiscount = 0,
    int taxAmount = 0,
    int extraFee = 0,
    String notes = '',
    String? existingSaleId,
  }) async {
    PermissionGuard.require(actor, PermissionCode.posAccess);
    if (status != 'draft' && status != 'held') {
      throw const ValidationFailure('Status simpan sementara tidak valid.');
    }
    if (items.isEmpty) {
      throw const ValidationFailure('Keranjang kosong tidak dapat disimpan.');
    }

    final totals = PosTotals.calculate(
      items: items,
      transactionDiscount: transactionDiscount,
      taxAmount: taxAmount,
      extraFee: extraFee,
    );
    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final saleId = existingSaleId ?? AppUuid.generate();
    final tempInvoice = '${status.toUpperCase()}-$now';

    await _db.transaction(() async {
      if (existingSaleId != null) {
        await (_db.delete(_db.saleItems)
              ..where((i) => i.saleId.equals(existingSaleId)))
            .go();
        await (_db.update(_db.sales)..where((s) => s.id.equals(existingSaleId)))
            .write(
          SalesCompanion(
            status: Value(status),
            customerId: Value(customerId),
            subtotal: Value(totals.subtotal),
            discountAmount: Value(totals.itemDiscounts + transactionDiscount),
            taxAmount: Value(totals.taxAmount),
            extraFee: Value(extraFee),
            totalAmount: Value(totals.grandTotal),
            notes: Value(notes.trim()),
            updatedAt: Value(now),
          ),
        );
      } else {
        await _db.into(_db.sales).insert(
              SalesCompanion.insert(
                id: saleId,
                invoiceNumber: tempInvoice,
                shiftId: Value(shiftId),
                cashierId: actor.id,
                customerId: Value(customerId),
                status: status,
                subtotal: Value(totals.subtotal),
                discountAmount:
                    Value(totals.itemDiscounts + transactionDiscount),
                taxAmount: Value(totals.taxAmount),
                extraFee: Value(extraFee),
                totalAmount: Value(totals.grandTotal),
                notes: Value(notes.trim()),
                createdAt: now,
                updatedAt: now,
                deviceId: Value(deviceId),
                sourceDeviceId: Value(deviceId),
              ),
            );
      }

      for (final item in items) {
        await _db.into(_db.saleItems).insert(
              SaleItemsCompanion.insert(
                id: AppUuid.generate(),
                saleId: saleId,
                productId: item.productId,
                variantId: Value(item.variantId),
                productName: item.productName,
                sku: item.sku,
                barcode: Value(item.barcode),
                sellPrice: item.sellPrice,
                costPrice: item.costPrice,
                qty: item.qty,
                discountAmount: Value(item.discountAmount),
                taxAmount: Value(item.taxAmount),
                lineTotal: item.lineTotal,
              ),
            );
      }
    });

    return (await getSaleById(saleId))!;
  }

  @override
  Future<List<SaleEntity>> getHeldAndDraftSales() async {
    final rows = await (_db.select(_db.sales)
          ..where(
            (s) =>
                (s.status.equals('held') | s.status.equals('draft')) &
                s.deletedAt.isNull(),
          )
          ..orderBy([(s) => OrderingTerm.desc(s.updatedAt)]))
        .get();
    return _hydrateSales(rows);
  }

  @override
  Future<SaleEntity?> getSaleById(String saleId) async {
    final row = await (_db.select(_db.sales)
          ..where((s) => s.id.equals(saleId) & s.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) return null;
    final hydrated = await _hydrateSales([row]);
    return hydrated.firstOrNull;
  }

  @override
  Future<void> deleteHeldOrDraft({
    required UserEntity actor,
    required String saleId,
  }) async {
    PermissionGuard.require(actor, PermissionCode.posAccess);
    final row = await (_db.select(_db.sales)..where((s) => s.id.equals(saleId)))
        .getSingleOrNull();
    if (row == null) return;
    if (row.status == 'completed') {
      throw const ValidationFailure(
        'Transaksi selesai tidak dapat dihapus. Gunakan Void/Retur.',
      );
    }

    await _db.transaction(() async {
      await (_db.delete(_db.saleItems)..where((i) => i.saleId.equals(saleId)))
          .go();
      await (_db.delete(_db.sales)..where((s) => s.id.equals(saleId))).go();
    });
  }

  @override
  Future<List<SaleEntity>> getRecentCompletedSales({int limit = 50}) async {
    final rows = await (_db.select(_db.sales)
          ..where((s) => s.status.equals('completed') & s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.desc(s.completedAt)])
          ..limit(limit))
        .get();
    return _hydrateSales(rows);
  }

  Future<List<SaleEntity>> _hydrateSales(List<SaleRow> rows) async {
    if (rows.isEmpty) return [];
    final saleIds = rows.map((r) => r.id).toList();

    final itemRows = await (_db.select(_db.saleItems)
          ..where((i) => i.saleId.isIn(saleIds)))
        .get();
    final paymentRows = await (_db.select(_db.salePayments)
          ..where((p) => p.saleId.isIn(saleIds)))
        .get();

    final itemsBySale = <String, List<CartItem>>{};
    for (final i in itemRows) {
      itemsBySale.putIfAbsent(i.saleId, () => []).add(
            CartItem(
              productId: i.productId,
              variantId: i.variantId,
              productName: i.productName,
              sku: i.sku,
              barcode: i.barcode,
              sellPrice: i.sellPrice,
              costPrice: i.costPrice,
              qty: i.qty,
              discountAmount: i.discountAmount,
              taxAmount: i.taxAmount,
              availableStock: 0,
            ),
          );
    }

    final paymentsBySale = <String, List<PaymentEntry>>{};
    for (final p in paymentRows) {
      paymentsBySale.putIfAbsent(p.saleId, () => []).add(
            PaymentEntry(
              method: PaymentMethod.fromCode(p.method),
              amount: p.amount,
              referenceNo: p.referenceNo,
            ),
          );
    }

    return rows.map((r) {
      return SaleEntity(
        id: r.id,
        invoiceNumber: r.invoiceNumber,
        shiftId: r.shiftId,
        cashierId: r.cashierId,
        customerId: r.customerId,
        status: r.status,
        subtotal: r.subtotal,
        discountAmount: r.discountAmount,
        taxAmount: r.taxAmount,
        extraFee: r.extraFee,
        totalAmount: r.totalAmount,
        paidAmount: r.paidAmount,
        changeAmount: r.changeAmount,
        notes: r.notes,
        completedAt: r.completedAt != null
            ? DateTime.fromMillisecondsSinceEpoch(r.completedAt!)
            : null,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
        items: itemsBySale[r.id] ?? const [],
        payments: paymentsBySale[r.id] ?? const [],
      );
    }).toList();
  }
}
