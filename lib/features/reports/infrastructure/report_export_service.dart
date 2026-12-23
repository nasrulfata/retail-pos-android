import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';

class ReportExportService {
  Future<Uint8List> exportToPdfBytes({
    required String storeName,
    required ComprehensiveReportEntity report,
    required bool includeProfit,
  }) async {
    final doc = pw.Document();
    final startStr = DateTimeHelper.formatDate(report.filter.dateRange.start);
    final endStr = DateTimeHelper.formatDate(report.filter.dateRange.end);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            storeName,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('Laporan Penjualan & Keuangan ($startStr - $endStr)'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: const ['Metrik', 'Nilai'],
            data: [
              ['Penjualan Kotor', CurrencyFormatter.formatIdr(report.grossSales)],
              ['Total Diskon', CurrencyFormatter.formatIdr(report.totalDiscounts)],
              ['Total Retur', CurrencyFormatter.formatIdr(report.totalReturnsRefund)],
              ['Penjualan Bersih', CurrencyFormatter.formatIdr(report.netSales)],
              if (includeProfit) ...[
                ['Total HPP', CurrencyFormatter.formatIdr(report.cogsTotal)],
                ['Keuntungan Kotor', CurrencyFormatter.formatIdr(report.grossProfit)],
              ],
              ['Transaksi Selesai', '${report.completedTransactions}'],
              ['Transaksi Void', '${report.voidedTransactions}'],
              ['Total Pembelian', CurrencyFormatter.formatIdr(report.totalPurchases)],
              ['Kas Masuk', CurrencyFormatter.formatIdr(report.totalCashIn)],
              ['Kas Keluar', CurrencyFormatter.formatIdr(report.totalCashOut)],
            ],
          ),
          pw.SizedBox(height: 16),
          if (report.topSellingProducts.isNotEmpty) ...[
            pw.Text(
              'Produk Terlaris',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: [
                'SKU',
                'Produk',
                'Qty',
                'Omzet',
                if (includeProfit) 'Laba Kotor',
              ],
              data: report.topSellingProducts
                  .map(
                    (p) => [
                      p.sku,
                      p.productName,
                      CurrencyFormatter.formatNumber(p.qtySold),
                      CurrencyFormatter.formatIdr(p.revenue),
                      if (includeProfit)
                        CurrencyFormatter.formatIdr(p.grossProfit),
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 16),
          ],
          if (report.cashierPerformance.isNotEmpty) ...[
            pw.Text(
              'Performa Kasir',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: const ['Kasir', 'Transaksi', 'Total Penjualan'],
              data: report.cashierPerformance
                  .map(
                    (c) => [
                      c.cashierName,
                      '${c.transactionCount}',
                      CurrencyFormatter.formatIdr(c.totalSales),
                    ],
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  Uint8List exportToExcelBytes({
    required ComprehensiveReportEntity report,
    required bool includeProfit,
  }) {
    final excel = Excel.createExcel();
    final summarySheet = excel['Ringkasan'];
    excel.setDefaultSheet('Ringkasan');

    summarySheet.appendRow([TextCellValue('Metrik'), TextCellValue('Nilai')]);
    summarySheet.appendRow([
      TextCellValue('Penjualan Kotor'),
      IntCellValue(report.grossSales),
    ]);
    summarySheet.appendRow([
      TextCellValue('Total Diskon'),
      IntCellValue(report.totalDiscounts),
    ]);
    summarySheet.appendRow([
      TextCellValue('Total Retur'),
      IntCellValue(report.totalReturnsRefund),
    ]);
    summarySheet.appendRow([
      TextCellValue('Penjualan Bersih'),
      IntCellValue(report.netSales),
    ]);
    if (includeProfit) {
      summarySheet.appendRow([
        TextCellValue('HPP'),
        IntCellValue(report.cogsTotal),
      ]);
      summarySheet.appendRow([
        TextCellValue('Keuntungan Kotor'),
        IntCellValue(report.grossProfit),
      ]);
    }
    summarySheet.appendRow([
      TextCellValue('Transaksi Selesai'),
      IntCellValue(report.completedTransactions),
    ]);
    summarySheet.appendRow([
      TextCellValue('Transaksi Void'),
      IntCellValue(report.voidedTransactions),
    ]);
    summarySheet.appendRow([
      TextCellValue('Total Pembelian'),
      IntCellValue(report.totalPurchases),
    ]);

    final productsSheet = excel['Produk Terlaris'];
    productsSheet.appendRow([
      TextCellValue('SKU'),
      TextCellValue('Nama Produk'),
      TextCellValue('Qty Terjual'),
      TextCellValue('Omzet'),
      if (includeProfit) TextCellValue('Laba Kotor'),
      TextCellValue('Stok Saat Ini'),
    ]);
    for (final p in report.topSellingProducts) {
      productsSheet.appendRow([
        TextCellValue(p.sku),
        TextCellValue(p.productName),
        DoubleCellValue(p.qtySold),
        IntCellValue(p.revenue),
        if (includeProfit) IntCellValue(p.grossProfit),
        DoubleCellValue(p.currentStock),
      ]);
    }

    final paymentSheet = excel['Metode Pembayaran'];
    paymentSheet.appendRow([TextCellValue('Metode'), TextCellValue('Total')]);
    report.paymentMethodTotals.forEach((method, total) {
      paymentSheet.appendRow([TextCellValue(method), IntCellValue(total)]);
    });

    final encoded = excel.encode();
    if (encoded == null) {
      throw const DatabaseFailure('Gagal membuat file Excel laporan.');
    }
    return Uint8List.fromList(encoded);
  }
}
