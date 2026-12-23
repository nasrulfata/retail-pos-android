import 'package:equatable/equatable.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

class ReportFilter extends Equatable {
  const ReportFilter({
    required this.dateRange,
    this.categoryId,
    this.productId,
    this.cashierId,
  });

  final DateRangeFilter dateRange;
  final String? categoryId;
  final String? productId;
  final String? cashierId;

  ReportFilter copyWith({
    DateRangeFilter? dateRange,
    String? categoryId,
    bool clearCategory = false,
    String? productId,
    bool clearProduct = false,
    String? cashierId,
    bool clearCashier = false,
  }) {
    return ReportFilter(
      dateRange: dateRange ?? this.dateRange,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      productId: clearProduct ? null : (productId ?? this.productId),
      cashierId: clearCashier ? null : (cashierId ?? this.cashierId),
    );
  }

  @override
  List<Object?> get props => [dateRange, categoryId, productId, cashierId];
}

class DailySalesPoint extends Equatable {
  const DailySalesPoint({
    required this.dateLabel,
    required this.revenue,
    required this.transactionCount,
  });

  final String dateLabel;
  final int revenue;
  final int transactionCount;

  @override
  List<Object?> get props => [dateLabel, revenue, transactionCount];
}

class CashierPerformanceItem extends Equatable {
  const CashierPerformanceItem({
    required this.cashierId,
    required this.cashierName,
    required this.transactionCount,
    required this.totalSales,
  });

  final String cashierId;
  final String cashierName;
  final int transactionCount;
  final int totalSales;

  @override
  List<Object?> get props =>
      [cashierId, cashierName, transactionCount, totalSales];
}

class ProductSalesReportItem extends Equatable {
  const ProductSalesReportItem({
    required this.productId,
    required this.sku,
    required this.productName,
    required this.qtySold,
    required this.revenue,
    required this.grossProfit,
    required this.currentStock,
  });

  final String productId;
  final String sku;
  final String productName;
  final double qtySold;
  final int revenue;
  final int grossProfit;
  final double currentStock;

  @override
  List<Object?> get props => [
        productId,
        sku,
        productName,
        qtySold,
        revenue,
        grossProfit,
        currentStock,
      ];
}

class ComprehensiveReportEntity extends Equatable {
  const ComprehensiveReportEntity({
    required this.filter,
    required this.grossSales,
    required this.totalDiscounts,
    required this.totalReturnsRefund,
    required this.netSales,
    required this.cogsTotal,
    required this.grossProfit,
    required this.completedTransactions,
    required this.voidedTransactions,
    required this.totalPurchases,
    required this.totalCashIn,
    required this.totalCashOut,
    required this.paymentMethodTotals,
    required this.dailySales,
    required this.cashierPerformance,
    required this.topSellingProducts,
    required this.unsoldProducts,
  });

  final ReportFilter filter;
  final int grossSales;
  final int totalDiscounts;
  final int totalReturnsRefund;
  final int netSales;
  final int cogsTotal;
  final int grossProfit;
  final int completedTransactions;
  final int voidedTransactions;
  final int totalPurchases;
  final int totalCashIn;
  final int totalCashOut;
  final Map<String, int> paymentMethodTotals;
  final List<DailySalesPoint> dailySales;
  final List<CashierPerformanceItem> cashierPerformance;
  final List<ProductSalesReportItem> topSellingProducts;
  final List<ProductSalesReportItem> unsoldProducts;

  @override
  List<Object?> get props => [
        filter,
        grossSales,
        totalDiscounts,
        totalReturnsRefund,
        netSales,
        cogsTotal,
        grossProfit,
        completedTransactions,
        voidedTransactions,
        totalPurchases,
        totalCashIn,
        totalCashOut,
        paymentMethodTotals,
        dailySales,
        cashierPerformance,
        topSellingProducts,
        unsoldProducts,
      ];
}
