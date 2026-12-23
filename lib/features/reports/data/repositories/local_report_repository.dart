import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';
import 'package:retail_pos/features/reports/domain/repositories/report_repository.dart';

class LocalReportRepository implements ReportRepository {
  LocalReportRepository(this._db);

  final AppDatabase _db;

  @override
  Future<ComprehensiveReportEntity> generateReport({
    required UserEntity actor,
    required ReportFilter filter,
  }) async {
    PermissionGuard.require(actor, PermissionCode.reportsView);
    final canViewProfit =
        PermissionGuard.hasPermission(actor, PermissionCode.reportsProfitView);

    final startMs = filter.dateRange.start.millisecondsSinceEpoch;
    final endMs = filter.dateRange.end.millisecondsSinceEpoch;

    // 1. Load products (filtered by category/product if specified)
    final allProducts = await (_db.select(_db.products)
          ..where((p) => p.deletedAt.isNull()))
        .get();
    final productById = {for (final p in allProducts) p.id: p};

    final filteredProductIds = allProducts
        .where((p) {
          if (filter.categoryId != null &&
              p.categoryId != filter.categoryId) {
            return false;
          }
          if (filter.productId != null && p.id != filter.productId) {
            return false;
          }
          return true;
        })
        .map((p) => p.id)
        .toSet();

    // 2. Load sales in period
    final salesQuery = _db.select(_db.sales)
      ..where(
        (s) =>
            s.deletedAt.isNull() &
            s.createdAt.isBetweenValues(startMs, endMs) &
            (s.status.equals('completed') | s.status.equals('voided')),
      );
    if (filter.cashierId != null) {
      salesQuery.where((s) => s.cashierId.equals(filter.cashierId!));
    }
    final periodSales = await salesQuery.get();

    final completedSales =
        periodSales.where((s) => s.status == 'completed').toList();
    final voidedCount = periodSales.where((s) => s.status == 'voided').length;
    final completedIds = completedSales.map((s) => s.id).toList();

    // 3. Load sale items & payments for completed sales
    final saleItems = completedIds.isEmpty
        ? <SaleItemRow>[]
        : await (_db.select(_db.saleItems)
              ..where((i) => i.saleId.isIn(completedIds)))
            .get();

    final salePayments = completedIds.isEmpty
        ? <SalePaymentRow>[]
        : await (_db.select(_db.salePayments)
              ..where((p) => p.saleId.isIn(completedIds)))
            .get();

    // 4. Load returns in period
    final returnsRows = await (_db.select(_db.returns)
          ..where(
            (r) =>
                r.deletedAt.isNull() &
                r.returnedAt.isBetweenValues(startMs, endMs),
          ))
        .get();
    final returnIds = returnsRows.map((r) => r.id).toList();
    final returnItemsRows = returnIds.isEmpty
        ? <ReturnItemRow>[]
        : await (_db.select(_db.returnItems)
              ..where((ri) => ri.returnId.isIn(returnIds)))
            .get();

    final returnedQtyBySaleItem = <String, double>{};
    final returnedQtyByProduct = <String, double>{};
    final returnedRefundByProduct = <String, int>{};
    var totalReturnsRefund = 0;

    for (final ri in returnItemsRows) {
      if (filter.categoryId != null || filter.productId != null) {
        if (!filteredProductIds.contains(ri.productId)) continue;
      }
      returnedQtyBySaleItem[ri.saleItemId] =
          (returnedQtyBySaleItem[ri.saleItemId] ?? 0) + ri.qty;
      returnedQtyByProduct[ri.productId] =
          (returnedQtyByProduct[ri.productId] ?? 0) + ri.qty;
      returnedRefundByProduct[ri.productId] =
          (returnedRefundByProduct[ri.productId] ?? 0) + ri.refundAmount;
      totalReturnsRefund += ri.refundAmount;
    }

    // If no product/category filter, also ensure returns without items or exact refund sums match
    if (filter.categoryId == null && filter.productId == null) {
      totalReturnsRefund =
          returnsRows.fold<int>(0, (sum, r) => sum + r.refundAmount);
    }

    // 5. Aggregate sale items
    final hasProductFilter =
        filter.categoryId != null || filter.productId != null;
    var grossSales = 0;
    var totalDiscounts = 0;
    var cogsTotal = 0;

    final productAgg = <String, _ProductAgg>{};
    final saleTotalByFilteredItems = <String, int>{};

    for (final item in saleItems) {
      if (hasProductFilter && !filteredProductIds.contains(item.productId)) {
        continue;
      }
      final retQty = returnedQtyBySaleItem[item.id] ?? 0;
      final netQty = (item.qty - retQty).clamp(0, item.qty).toDouble();

      grossSales += item.lineTotal;
      totalDiscounts += item.discountAmount;
      cogsTotal += (item.costPrice * netQty).round();

      saleTotalByFilteredItems[item.saleId] =
          (saleTotalByFilteredItems[item.saleId] ?? 0) + item.lineTotal;

      final agg = productAgg.putIfAbsent(
        item.productId,
        () => _ProductAgg(
          productId: item.productId,
          sku: item.sku,
          name: item.productName,
          currentStock: productById[item.productId]?.stockQty ?? 0,
        ),
      );
      agg.qtySold += netQty;
      agg.revenue += item.lineTotal;
      agg.cogs += (item.costPrice * netQty).round();
    }

    if (!hasProductFilter) {
      // Include transaction-level discounts & extra fees from sales headers
      grossSales =
          completedSales.fold<int>(0, (sum, s) => sum + s.totalAmount);
      totalDiscounts =
          completedSales.fold<int>(0, (sum, s) => sum + s.discountAmount);
    }

    final netSales = (grossSales - totalReturnsRefund).clamp(0, grossSales);
    final grossProfit = canViewProfit ? (netSales - cogsTotal) : 0;

    // 6. Payment method breakdown (subtracting change from cash)
    final changeBySale = {
      for (final s in completedSales) s.id: s.changeAmount,
    };
    final paymentTotals = <String, int>{};
    for (final p in salePayments) {
      paymentTotals[p.method] = (paymentTotals[p.method] ?? 0) + p.amount;
    }
    if (paymentTotals.containsKey('cash')) {
      final totalChange =
          changeBySale.values.fold<int>(0, (sum, c) => sum + c);
      paymentTotals['cash'] =
          (paymentTotals['cash']! - totalChange).clamp(0, paymentTotals['cash']!);
    }

    // 7. Daily sales chart points
    final dailyMap = <String, _DailyAgg>{};
    final dayFmt = DateFormat('dd/MM');
    for (final s in completedSales) {
      final dt =
          DateTime.fromMillisecondsSinceEpoch(s.completedAt ?? s.createdAt);
      final key = DateFormat('yyyy-MM-dd').format(dt);
      final label = dayFmt.format(dt);
      final amt = hasProductFilter
          ? (saleTotalByFilteredItems[s.id] ?? 0)
          : s.totalAmount;
      if (hasProductFilter && amt == 0) continue;

      final d = dailyMap.putIfAbsent(key, () => _DailyAgg(label));
      d.revenue += amt;
      d.count += 1;
    }
    final sortedDailyKeys = dailyMap.keys.toList()..sort();
    final dailySales = sortedDailyKeys
        .map(
          (k) => DailySalesPoint(
            dateLabel: dailyMap[k]!.label,
            revenue: dailyMap[k]!.revenue,
            transactionCount: dailyMap[k]!.count,
          ),
        )
        .toList();

    // 8. Cashier performance
    final users = await _db.select(_db.users).get();
    final userMap = {for (final u in users) u.id: u.fullName};
    final cashierAgg = <String, _CashierAgg>{};
    for (final s in completedSales) {
      final amt = hasProductFilter
          ? (saleTotalByFilteredItems[s.id] ?? 0)
          : s.totalAmount;
      if (hasProductFilter && amt == 0) continue;
      final c = cashierAgg.putIfAbsent(
        s.cashierId,
        () => _CashierAgg(s.cashierId, userMap[s.cashierId] ?? 'Kasir'),
      );
      c.count += 1;
      c.total += amt;
    }
    final cashierPerf = cashierAgg.values
        .map(
          (c) => CashierPerformanceItem(
            cashierId: c.id,
            cashierName: c.name,
            transactionCount: c.count,
            totalSales: c.total,
          ),
        )
        .toList()
      ..sort((a, b) => b.totalSales.compareTo(a.totalSales));

    // 9. Top selling & unsold products
    final soldList = productAgg.values.map((a) {
      final retRefund = returnedRefundByProduct[a.productId] ?? 0;
      final netRev = (a.revenue - retRefund).clamp(0, a.revenue);
      return ProductSalesReportItem(
        productId: a.productId,
        sku: a.sku,
        productName: a.name,
        qtySold: a.qtySold,
        revenue: netRev,
        grossProfit: canViewProfit ? (netRev - a.cogs) : 0,
        currentStock: a.currentStock,
      );
    }).toList()
      ..sort((a, b) => b.qtySold.compareTo(a.qtySold));

    final soldProductIds = soldList.map((e) => e.productId).toSet();
    final unsoldList = allProducts
        .where(
          (p) =>
              p.isActive &&
              filteredProductIds.contains(p.id) &&
              !soldProductIds.contains(p.id),
        )
        .map(
          (p) => ProductSalesReportItem(
            productId: p.id,
            sku: p.sku,
            productName: p.name,
            qtySold: 0,
            revenue: 0,
            grossProfit: 0,
            currentStock: p.stockQty,
          ),
        )
        .toList();

    // 10. Purchases & Cash In/Out in period
    final purchasesRows = await (_db.select(_db.purchases)
          ..where(
            (p) =>
                p.deletedAt.isNull() &
                p.purchasedAt.isBetweenValues(startMs, endMs),
          ))
        .get();
    final totalPurchases =
        purchasesRows.fold<int>(0, (sum, p) => sum + p.totalAmount);

    final cashTxRows = await (_db.select(_db.cashTransactions)
          ..where((t) => t.createdAt.isBetweenValues(startMs, endMs)))
        .get();
    var totalCashIn = 0;
    var totalCashOut = 0;
    for (final tx in cashTxRows) {
      if (tx.type == 'cash_in') {
        totalCashIn += tx.amount;
      } else {
        totalCashOut += tx.amount;
      }
    }

    return ComprehensiveReportEntity(
      filter: filter,
      grossSales: grossSales,
      totalDiscounts: totalDiscounts,
      totalReturnsRefund: totalReturnsRefund,
      netSales: netSales,
      cogsTotal: canViewProfit ? cogsTotal : 0,
      grossProfit: grossProfit,
      completedTransactions: completedSales.length,
      voidedTransactions: voidedCount,
      totalPurchases: totalPurchases,
      totalCashIn: totalCashIn,
      totalCashOut: totalCashOut,
      paymentMethodTotals: paymentTotals,
      dailySales: dailySales,
      cashierPerformance: cashierPerf,
      topSellingProducts: soldList.take(15).toList(),
      unsoldProducts: unsoldList.take(15).toList(),
    );
  }
}

class _ProductAgg {
  _ProductAgg({
    required this.productId,
    required this.sku,
    required this.name,
    required this.currentStock,
  });

  final String productId;
  final String sku;
  final String name;
  final double currentStock;
  double qtySold = 0;
  int revenue = 0;
  int cogs = 0;
}

class _DailyAgg {
  _DailyAgg(this.label);
  final String label;
  int revenue = 0;
  int count = 0;
}

class _CashierAgg {
  _CashierAgg(this.id, this.name);
  final String id;
  final String name;
  int count = 0;
  int total = 0;
}
