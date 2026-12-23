import 'package:equatable/equatable.dart';

class TopProductStat extends Equatable {
  const TopProductStat({
    required this.productId,
    required this.productName,
    required this.qtySold,
    required this.totalRevenue,
  });

  final String productId;
  final String productName;
  final double qtySold;
  final int totalRevenue;

  @override
  List<Object?> get props => [productId, productName, qtySold, totalRevenue];
}

class LowStockProduct extends Equatable {
  const LowStockProduct({
    required this.productId,
    required this.name,
    required this.sku,
    required this.stockQty,
    required this.minStock,
  });

  final String productId;
  final String name;
  final String sku;
  final double stockQty;
  final double minStock;

  bool get isOutOfStock => stockQty <= 0;

  @override
  List<Object?> get props => [productId, name, sku, stockQty, minStock];
}

class RecentActivityItem extends Equatable {
  const RecentActivityItem({
    required this.id,
    required this.action,
    required this.entityType,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String entityType;
  final DateTime createdAt;

  @override
  List<Object?> get props => [id, action, entityType, createdAt];
}

class DashboardSummary extends Equatable {
  const DashboardSummary({
    required this.totalRevenue,
    required this.transactionCount,
    required this.grossProfit,
    required this.totalItemsSold,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.topProducts,
    required this.lowStockProducts,
    required this.recentActivities,
  });

  final int totalRevenue;
  final int transactionCount;
  final int grossProfit;
  final double totalItemsSold;
  final int lowStockCount;
  final int outOfStockCount;
  final List<TopProductStat> topProducts;
  final List<LowStockProduct> lowStockProducts;
  final List<RecentActivityItem> recentActivities;

  @override
  List<Object?> get props => [
        totalRevenue,
        transactionCount,
        grossProfit,
        totalItemsSold,
        lowStockCount,
        outOfStockCount,
        topProducts,
        lowStockProducts,
        recentActivities,
      ];
}
