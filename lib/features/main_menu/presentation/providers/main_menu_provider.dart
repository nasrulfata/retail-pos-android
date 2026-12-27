import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

class MainMenuOverview {
  const MainMenuOverview({
    required this.todaySales,
    required this.todayTransactions,
    required this.lowStockCount,
    required this.todayExpenses,
    required this.heldSalesCount,
    required this.hasBackup,
  });

  final int todaySales;
  final int todayTransactions;
  final int lowStockCount;
  final int todayExpenses;
  final int heldSalesCount;
  final bool hasBackup;
}

final mainMenuOverviewProvider = FutureProvider<MainMenuOverview>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final todayFilter = DateRangeFilter.fromPreset(DateFilterPreset.today);
  final summary = await ref.watch(dashboardRepositoryProvider).getSummary(todayFilter);

  final startEpoch = todayFilter.start.millisecondsSinceEpoch;
  final endEpoch = todayFilter.end.millisecondsSinceEpoch;

  final cashOutRows = await (db.select(db.cashTransactions)
        ..where(
          (c) =>
              c.type.equals('cash_out') &
              c.createdAt.isBiggerOrEqualValue(startEpoch) &
              c.createdAt.isSmallerOrEqualValue(endEpoch),
        ))
      .get();
  final cashOutTotal = cashOutRows.fold<int>(0, (sum, r) => sum + r.amount);

  final expenseRows = await (db.select(db.expenses)
        ..where(
          (e) =>
              e.deletedAt.isNull() &
              e.expenseDate.isBiggerOrEqualValue(startEpoch) &
              e.expenseDate.isSmallerOrEqualValue(endEpoch),
        ))
      .get();
  final expenseTotal = expenseRows.fold<int>(0, (sum, r) => sum + r.amount);

  final heldRows = await (db.select(db.sales)
        ..where((s) => s.status.equals('held') & s.deletedAt.isNull()))
      .get();

  final backupSetting = await (db.select(db.appSettings)
        ..where((a) => a.key.equals('last_backup_at')))
      .getSingleOrNull();
  final backupAudit = await (db.select(db.auditLogs)
        ..where((a) => a.action.equals('BACKUP_CREATE'))
        ..limit(1))
      .getSingleOrNull();

  return MainMenuOverview(
    todaySales: summary.todaySales,
    todayTransactions: summary.todayTransactions,
    lowStockCount: summary.lowStockCount,
    todayExpenses: cashOutTotal + expenseTotal,
    heldSalesCount: heldRows.length,
    hasBackup:
        (backupSetting != null && backupSetting.value.isNotEmpty) ||
            backupAudit != null,
  );
});
