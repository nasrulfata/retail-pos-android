import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/theme/app_theme.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:retail_pos/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:retail_pos/shared/models/date_filter.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).currentUser;
    final filter = ref.watch(dashboardFilterProvider);
    final summaryAsync = ref.watch(dashboardSummaryProvider);
    final canViewProfit = PermissionGuard.hasPermission(
      user,
      PermissionCode.reportsProfitView,
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dashboard'),
            if (user != null)
              Text(
                '${user.fullName} (${user.roleName})',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(dashboardSummaryProvider),
          ),
        ],
      ),
      body: Column(
        children: [
          _DateFilterBar(
            currentFilter: filter,
            onSelectPreset: (preset) async {
              if (preset == DateFilterPreset.custom) {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                  initialDateRange: DateTimeRange(
                    start: filter.start,
                    end: filter.end,
                  ),
                );
                if (picked != null) {
                  ref.read(dashboardFilterProvider.notifier).state =
                      DateRangeFilter.fromPreset(
                    DateFilterPreset.custom,
                    customStart: picked.start,
                    customEnd: picked.end,
                  );
                }
              } else {
                ref.read(dashboardFilterProvider.notifier).state =
                    DateRangeFilter.fromPreset(preset);
              }
            },
          ),
          Expanded(
            child: summaryAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(dashboardSummaryProvider),
              ),
              data: (summary) => _DashboardContent(
                summary: summary,
                canViewProfit: canViewProfit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateFilterBar extends StatelessWidget {
  const _DateFilterBar({
    required this.currentFilter,
    required this.onSelectPreset,
  });

  final DateRangeFilter currentFilter;
  final void Function(DateFilterPreset preset) onSelectPreset;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: DateFilterPreset.values.map((preset) {
          final selected = currentFilter.preset == preset;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(preset.label),
              selected: selected,
              onSelected: (_) => onSelectPreset(preset),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.summary,
    required this.canViewProfit,
  });

  final DashboardSummary summary;
  final bool canViewProfit;

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoints.isTablet(context);
    final kpis = <_KpiItem>[
      _KpiItem(
        title: 'Total Omzet',
        value: CurrencyFormatter.formatIdr(summary.totalRevenue),
        icon: Icons.payments_outlined,
        color: Colors.teal,
      ),
      _KpiItem(
        title: 'Jumlah Transaksi',
        value: CurrencyFormatter.formatNumber(summary.transactionCount),
        icon: Icons.receipt_long_outlined,
        color: Colors.blue,
      ),
      if (canViewProfit)
        _KpiItem(
          title: 'Keuntungan Kotor',
          value: CurrencyFormatter.formatIdr(summary.grossProfit),
          icon: Icons.trending_up_outlined,
          color: Colors.green,
        ),
      _KpiItem(
        title: 'Barang Terjual',
        value: CurrencyFormatter.formatNumber(summary.totalItemsSold),
        icon: Icons.inventory_2_outlined,
        color: Colors.indigo,
      ),
      _KpiItem(
        title: 'Stok Menipis',
        value: '${summary.lowStockCount}',
        icon: Icons.warning_amber_outlined,
        color: Colors.orange,
      ),
      _KpiItem(
        title: 'Stok Habis',
        value: '${summary.outOfStockCount}',
        icon: Icons.error_outline,
        color: Colors.red,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: isTablet ? 3 : 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: isTablet ? 2.2 : 1.55,
          ),
          itemCount: kpis.length,
          itemBuilder: (context, index) => _KpiCard(item: kpis[index]),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'Produk Terlaris',
          child: summary.topProducts.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Belum ada transaksi pada periode ini.'),
                )
              : Column(
                  children: summary.topProducts
                      .map(
                        (p) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(p.productName),
                          trailing: Text(
                            '${CurrencyFormatter.formatNumber(p.qtySold)} terjual • ${CurrencyFormatter.formatIdr(p.totalRevenue)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Stok Menipis & Habis',
          child: summary.lowStockProducts.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Semua stok produk dalam kondisi aman.'),
                )
              : Column(
                  children: summary.lowStockProducts
                      .map(
                        (p) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(p.name),
                          subtitle: Text('SKU: ${p.sku}'),
                          trailing: Chip(
                            label: Text(
                              p.isOutOfStock
                                  ? 'Habis (0)'
                                  : 'Sisa ${CurrencyFormatter.formatNumber(p.stockQty)}',
                            ),
                            backgroundColor: p.isOutOfStock
                                ? Theme.of(context).colorScheme.errorContainer
                                : null,
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Aktivitas Terbaru',
          child: summary.recentActivities.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Belum ada aktivitas tercatat.'),
                )
              : Column(
                  children: summary.recentActivities
                      .map(
                        (a) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.history, size: 18),
                          title: Text(a.action),
                          subtitle: Text(a.entityType),
                          trailing: Text(
                            DateTimeHelper.formatDateTime(a.createdAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.item});

  final _KpiItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(item.icon, size: 20, color: item.color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                item.value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}
