import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/categories/presentation/providers/master_taxonomy_providers.dart';
import 'package:retail_pos/features/printer/presentation/providers/printer_provider.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';
import 'package:retail_pos/features/reports/presentation/providers/reports_provider.dart';
import 'package:retail_pos/shared/models/date_filter.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});

  Future<void> _exportPdf(
    BuildContext context,
    WidgetRef ref,
    ComprehensiveReportEntity report,
    bool includeProfit,
  ) async {
    try {
      final store =
          await ref.read(printerRepositoryProvider).getStoreReceiptInfo();
      final bytes = await ref.read(reportExportServiceProvider).exportToPdfBytes(
            storeName: store.storeName,
            report: report,
            includeProfit: includeProfit,
          );
      final dir = await getApplicationDocumentsDirectory();
      final outPath = p.join(
        dir.path,
        'laporan_retail_pos_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await File(outPath).writeAsBytes(bytes);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF tersimpan: $outPath')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal export PDF: $e')),
        );
      }
    }
  }

  Future<void> _exportExcel(
    BuildContext context,
    WidgetRef ref,
    ComprehensiveReportEntity report,
    bool includeProfit,
  ) async {
    try {
      final bytes = ref.read(reportExportServiceProvider).exportToExcelBytes(
            report: report,
            includeProfit: includeProfit,
          );
      final dir = await getApplicationDocumentsDirectory();
      final outPath = p.join(
        dir.path,
        'laporan_retail_pos_${DateTime.now().millisecondsSinceEpoch}.xlsx',
      );
      await File(outPath).writeAsBytes(bytes);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel tersimpan: $outPath')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal export Excel: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).currentUser;
    final filter = ref.watch(reportFilterProvider);
    final reportAsync = ref.watch(comprehensiveReportProvider);
    final categoriesAsync = ref.watch(categoriesListProvider);
    final canViewProfit =
        PermissionGuard.hasPermission(user, PermissionCode.reportsProfitView);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan & Analitik'),
        actions: [
          if (reportAsync.valueOrNull != null) ...[
            IconButton(
              tooltip: 'Export PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => _exportPdf(
                context,
                ref,
                reportAsync.valueOrNull!,
                canViewProfit,
              ),
            ),
            IconButton(
              tooltip: 'Export Excel',
              icon: const Icon(Icons.table_view_outlined),
              onPressed: () => _exportExcel(
                context,
                ref,
                reportAsync.valueOrNull!,
                canViewProfit,
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                ...DateFilterPreset.values.map((preset) {
                  final selected = filter.dateRange.preset == preset;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(preset.label),
                      selected: selected,
                      onSelected: (_) async {
                        if (preset == DateFilterPreset.custom) {
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2020),
                            lastDate:
                                DateTime.now().add(const Duration(days: 1)),
                            initialDateRange: DateTimeRange(
                              start: filter.dateRange.start,
                              end: filter.dateRange.end,
                            ),
                          );
                          if (picked != null) {
                            ref.read(reportFilterProvider.notifier).state =
                                filter.copyWith(
                              dateRange: DateRangeFilter.fromPreset(
                                DateFilterPreset.custom,
                                customStart: picked.start,
                                customEnd: picked.end,
                              ),
                            );
                          }
                        } else {
                          ref.read(reportFilterProvider.notifier).state =
                              filter.copyWith(
                            dateRange: DateRangeFilter.fromPreset(preset),
                          );
                        }
                      },
                    ),
                  );
                }),
                categoriesAsync.maybeWhen(
                  data: (cats) => cats.isEmpty
                      ? const SizedBox.shrink()
                      : DropdownButton<String?>(
                          value: filter.categoryId,
                          hint: const Text('Kategori'),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('Semua Kategori'),
                            ),
                            ...cats.map(
                              (c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(c.name),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            ref.read(reportFilterProvider.notifier).state =
                                v == null
                                    ? filter.copyWith(clearCategory: true)
                                    : filter.copyWith(categoryId: v);
                          },
                        ),
                  orElse: () => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          Expanded(
            child: reportAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(comprehensiveReportProvider),
              ),
              data: (report) {
                if (report == null) {
                  return const EmptyStateView(
                    icon: Icons.bar_chart,
                    title: 'Data laporan tidak tersedia',
                  );
                }
                return _ReportBody(
                  report: report,
                  includeProfit: canViewProfit,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({
    required this.report,
    required this.includeProfit,
  });

  final ComprehensiveReportEntity report;
  final bool includeProfit;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _ReportSection(
          title: 'Ringkasan Keuangan',
          child: Column(
            children: [
              _MetricRow('Penjualan Kotor', report.grossSales),
              _MetricRow('Total Diskon', -report.totalDiscounts),
              _MetricRow('Total Retur', -report.totalReturnsRefund),
              const Divider(),
              _MetricRow('Penjualan Bersih', report.netSales, isBold: true),
              if (includeProfit) ...[
                _MetricRow('HPP (COGS)', report.cogsTotal),
                _MetricRow('Keuntungan Kotor', report.grossProfit, isBold: true),
              ],
              const Divider(),
              _MetricRow('Total Pembelian', report.totalPurchases),
              _MetricRow('Kas Masuk', report.totalCashIn),
              _MetricRow('Kas Keluar', report.totalCashOut),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (report.dailySales.isNotEmpty) ...[
          _ReportSection(
            title: 'Grafik Penjualan Harian',
            child: _DailySalesBarChart(points: report.dailySales),
          ),
          const SizedBox(height: 12),
        ],
        _ReportSection(
          title: 'Metode Pembayaran',
          child: report.paymentMethodTotals.isEmpty
              ? const Text('Belum ada pembayaran pada periode ini.')
              : Column(
                  children: report.paymentMethodTotals.entries
                      .map((e) => _MetricRow(e.key.toUpperCase(), e.value))
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        _ReportSection(
          title: 'Performa Kasir',
          child: report.cashierPerformance.isEmpty
              ? const Text('Belum ada data transaksi kasir.')
              : Column(
                  children: report.cashierPerformance
                      .map(
                        (c) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(c.cashierName),
                          subtitle: Text('${c.transactionCount} transaksi'),
                          trailing: Text(
                            CurrencyFormatter.formatIdr(c.totalSales),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        _ReportSection(
          title: 'Produk Terlaris',
          child: report.topSellingProducts.isEmpty
              ? const Text('Belum ada produk terjual.')
              : Column(
                  children: report.topSellingProducts
                      .map(
                        (p) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(p.productName),
                          subtitle: Text(
                            'SKU: ${p.sku} • ${CurrencyFormatter.formatNumber(p.qtySold)} terjual',
                          ),
                          trailing: Text(
                            CurrencyFormatter.formatIdr(p.revenue),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        _ReportSection(
          title: 'Produk Tidak Laku',
          child: report.unsoldProducts.isEmpty
              ? const Text('Semua produk aktif terjual pada periode ini.')
              : Column(
                  children: report.unsoldProducts
                      .map(
                        (p) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(p.productName),
                          trailing: Text(
                            'Stok: ${CurrencyFormatter.formatNumber(p.currentStock)}',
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

class _DailySalesBarChart extends StatelessWidget {
  const _DailySalesBarChart({required this.points});

  final List<DailySalesPoint> points;

  @override
  Widget build(BuildContext context) {
    final maxRev = points.fold<int>(
      1,
      (m, p) => p.revenue > m ? p.revenue : m,
    );
    return SizedBox(
      height: 160,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: points.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, idx) {
          final pt = points[idx];
          final ratio = (pt.revenue / maxRev).clamp(0.05, 1.0);
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                CurrencyFormatter.formatNumber(pt.revenue ~/ 1000),
                style: const TextStyle(fontSize: 10),
              ),
              const SizedBox(height: 4),
              Container(
                width: 24,
                height: 100 * ratio,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 4),
              Text(pt.dateLabel, style: const TextStyle(fontSize: 11)),
            ],
          );
        },
      ),
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({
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
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow(this.label, this.amount, {this.isBold = false});

  final String label;
  final int amount;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    final style = isBold ? const TextStyle(fontWeight: FontWeight.bold) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(CurrencyFormatter.formatIdr(amount), style: style),
        ],
      ),
    );
  }
}
