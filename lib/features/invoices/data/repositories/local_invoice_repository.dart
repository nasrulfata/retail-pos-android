import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:retail_pos/features/invoices/domain/repositories/invoice_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';

class LocalInvoiceRepository implements InvoiceRepository {
  LocalInvoiceRepository(this._db);

  final AppDatabase _db;

  @override
  Future<InvoiceEntity?> getInvoiceBySaleId({
    required UserEntity actor,
    required String saleId,
  }) async {
    _requireInvoiceReadPermission(actor);

    final row = await (_db.select(_db.sales)
          ..where((s) => s.id.equals(saleId) & s.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) return null;

    if (actor.roleCode == RoleCode.cashier && row.cashierId != actor.id) {
      return null;
    }

    final hydrated = await _hydrateInvoices([row]);
    return hydrated.firstOrNull;
  }

  @override
  Future<List<InvoiceEntity>> searchInvoices({
    required UserEntity actor,
    required InvoiceFilter filter,
    int limit = 100,
  }) async {
    _requireInvoiceReadPermission(actor);

    final select = _db.select(_db.sales)
      ..where(
        (s) =>
            s.deletedAt.isNull() &
            (s.status.equals('completed') | s.status.equals('voided')),
      )
      ..orderBy([(s) => OrderingTerm.desc(s.completedAt)])
      ..limit(limit);

    // Cashiers only see their own invoices unless they also have reports.view
    final canViewAll =
        PermissionGuard.hasPermission(actor, PermissionCode.reportsView) ||
            actor.roleCode == RoleCode.owner ||
            actor.roleCode == RoleCode.admin;
    if (!canViewAll) {
      select.where((s) => s.cashierId.equals(actor.id));
    }

    if (filter.dateRange != null) {
      final startMs = filter.dateRange!.start.millisecondsSinceEpoch;
      final endMs = filter.dateRange!.end.millisecondsSinceEpoch;
      select.where((s) => s.completedAt.isBetweenValues(startMs, endMs));
    }

    if (filter.status != null) {
      if (filter.status == InvoiceStatus.voided) {
        select.where((s) => s.status.equals('voided'));
      } else {
        select.where(
          (s) =>
              s.invoiceStatus.equals(filter.status!.code) &
              s.status.isNotValue('voided'),
        );
      }
    }

    final rows = await select.get();
    final invoices = await _hydrateInvoices(rows);

    final cleanQuery = filter.query.trim().toLowerCase();
    if (cleanQuery.isEmpty) return invoices;

    return invoices.where((inv) {
      return inv.invoiceNumber.toLowerCase().contains(cleanQuery) ||
          inv.customer.name.toLowerCase().contains(cleanQuery) ||
          inv.cashierName.toLowerCase().contains(cleanQuery);
    }).toList();
  }

  void _requireInvoiceReadPermission(UserEntity actor) {
    if (PermissionGuard.hasPermission(actor, PermissionCode.reportsView)) {
      return;
    }
    PermissionGuard.require(actor, PermissionCode.posAccess);
  }

  Future<List<InvoiceEntity>> _hydrateInvoices(List<SaleRow> rows) async {
    if (rows.isEmpty) return [];
    final saleIds = rows.map((r) => r.id).toList();

    final itemRows = await (_db.select(_db.saleItems)
          ..where((i) => i.saleId.isIn(saleIds)))
        .get();
    final paymentRows = await (_db.select(_db.salePayments)
          ..where((p) => p.saleId.isIn(saleIds)))
        .get();

    final users = await _db.select(_db.users).get();
    final userMap = {for (final u in users) u.id: u.fullName};

    final customers = await _db.select(_db.customers).get();
    final customerMap = {for (final c in customers) c.id: c};

    final defaultStore = await (_db.select(_db.storeSettings)
          ..where((s) => s.id.equals(AppConstants.defaultStoreId)))
        .getSingleOrNull();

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
      final fallbackStoreName =
          defaultStore?.storeName ?? AppConstants.appName;
      final store = InvoiceStoreSnapshot.fromJsonString(
        r.storeSnapshotJson,
        fallbackName: fallbackStoreName,
      );

      final customer = r.customerSnapshotJson != null
          ? InvoiceCustomerSnapshot.fromJsonString(r.customerSnapshotJson)
          : _fallbackCustomer(
              r.customerId != null ? customerMap[r.customerId] : null,
            );

      final paymentInfo = InvoicePaymentInfoSnapshot.fromJsonString(
        r.paymentInfoSnapshotJson,
      );

      final status = r.status == 'voided'
          ? InvoiceStatus.voided
          : InvoiceStatus.fromCode(r.invoiceStatus);

      return InvoiceEntity(
        saleId: r.id,
        invoiceNumber: r.invoiceNumber,
        issuedAt: DateTime.fromMillisecondsSinceEpoch(
          r.invoiceGeneratedAt ?? r.completedAt ?? r.createdAt,
        ),
        cashierId: r.cashierId,
        cashierName:
            r.cashierNameSnapshot ?? userMap[r.cashierId] ?? 'Kasir',
        status: status,
        store: store,
        customer: customer,
        paymentInfo: paymentInfo,
        items: itemsBySale[r.id] ?? const [],
        payments: paymentsBySale[r.id] ?? const [],
        subtotal: r.subtotal,
        discountAmount: r.discountAmount,
        taxAmount: r.taxAmount,
        extraFee: r.extraFee,
        totalAmount: r.totalAmount,
        paidAmount: r.paidAmount,
        changeAmount: r.changeAmount,
        notes: r.notes,
      );
    }).toList();
  }

  InvoiceCustomerSnapshot _fallbackCustomer(CustomerRow? row) {
    if (row == null) {
      return const InvoiceCustomerSnapshot(name: 'Pelanggan Umum');
    }
    return InvoiceCustomerSnapshot(
      name: row.name,
      phone: row.phone,
      address: row.address,
    );
  }
}
