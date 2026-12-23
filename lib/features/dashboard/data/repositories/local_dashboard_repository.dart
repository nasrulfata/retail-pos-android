import 'package:drift/drift.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:retail_pos/features/dashboard/domain/repositories/dashboard_repository.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

class LocalDashboardRepository implements DashboardRepository {
  LocalDashboardRepository(this._db);

  final AppDatabase _db;

  @override
  Future<DashboardSummary> getSummary(DateRangeFilter filter) async {
    final startMs = filter.start.millisecondsSinceEpoch;
    final endMs = filter.end.millisecondsSinceEpoch;

    // 1. Sales summary (completed, non-deleted)
    final completedSales = await (_db.select(_db.sales)
          ..where(
            (s) =>
                s.status.equals('completed') &
                s.deletedAt.isNull() &
                s.completedAt.isBetweenValues(startMs, endMs),
          ))
        .get();

    var totalRevenue = 0;
    final saleIds = <String>[];
    for (final s in completedSales) {
      totalRevenue += s.totalAmount;
      saleIds.add(s.id);
    }

    // 2. Sale items for gross profit, items sold, and top products
    var totalItemsSold = 0.0;
    var totalCost = 0;
    final productStatsMap = <String, _ProductAccumulator>{};

    if (saleIds.isNotEmpty) {
      final items = await (_db.select(_db.saleItems)
            ..where((i) => i.saleId.isIn(saleIds)))
          .get();

      for (final item in items) {
        totalItemsSold += item.qty;
        totalCost += (item.costPrice * item.qty).round();

        final acc = productStatsMap.putIfAbsent(
          item.productId,
          () => _ProductAccumulator(item.productId, item.productName),
        );
        acc.qtySold += item.qty;
        acc.revenue += item.lineTotal;
      }
    }

    final topProducts = productStatsMap.values
        .map(
          (a) => TopProductStat(
            productId: a.productId,
            productName: a.productName,
            qtySold: a.qtySold,
            totalRevenue: a.revenue,
          ),
        )
        .toList()
      ..sort((a, b) => b.qtySold.compareTo(a.qtySold));

    // 3. Low stock & out of stock products
    final activeProducts = await (_db.select(_db.products)
          ..where((p) => p.isActive.equals(true) & p.deletedAt.isNull()))
        .get();

    final lowStockList = <LowStockProduct>[];
    var lowCount = 0;
    var outCount = 0;

    for (final p in activeProducts) {
      if (p.stockQty <= 0) {
        outCount++;
        lowStockList.add(
          LowStockProduct(
            productId: p.id,
            name: p.name,
            sku: p.sku,
            stockQty: p.stockQty,
            minStock: p.minStock,
          ),
        );
      } else if (p.stockQty <= p.minStock) {
        lowCount++;
        lowStockList.add(
          LowStockProduct(
            productId: p.id,
            name: p.name,
            sku: p.sku,
            stockQty: p.stockQty,
            minStock: p.minStock,
          ),
        );
      }
    }

    // 4. Recent audit activities
    final recentLogs = await (_db.select(_db.auditLogs)
          ..orderBy([(l) => OrderingTerm.desc(l.createdAt)])
          ..limit(10))
        .get();

    final activities = recentLogs
        .map(
          (l) => RecentActivityItem(
            id: l.id,
            action: l.action,
            entityType: l.entityType,
            createdAt: DateTime.fromMillisecondsSinceEpoch(l.createdAt),
          ),
        )
        .toList();

    return DashboardSummary(
      totalRevenue: totalRevenue,
      transactionCount: completedSales.length,
      grossProfit: totalRevenue - totalCost,
      totalItemsSold: totalItemsSold,
      lowStockCount: lowCount,
      outOfStockCount: outCount,
      topProducts: topProducts.take(5).toList(),
      lowStockProducts: lowStockList.take(10).toList(),
      recentActivities: activities,
    );
  }
}

class _ProductAccumulator {
  _ProductAccumulator(this.productId, this.productName);

  final String productId;
  final String productName;
  double qtySold = 0;
  int revenue = 0;
}
