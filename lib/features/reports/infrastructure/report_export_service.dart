import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';

enum ReportExportKind {
  penjualan('Penjualan', 'Laporan Penjualan'),
  pembelian('Pembelian', 'Laporan Pembelian'),
  keuntungan('Keuntungan', 'Laporan Keuntungan'),
  stok('Stok', 'Laporan Stok'),
  mutasiStok('Mutasi_Stok', 'Laporan Mutasi Stok'),
  produkTerlaris('Produk_Terlaris', 'Laporan Produk Terlaris'),
  shiftKasir('Shift_Kasir', 'Laporan Shift Kasir'),
  transaksi('Transaksi', 'Laporan Transaksi');

  const ReportExportKind(this.fileLabel, this.title);
  final String fileLabel;
  final String title;
}

enum ReportExportFormat {
  xlsx(
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'Excel (.xlsx)',
  ),
  pdf('pdf', 'application/pdf', 'PDF (.pdf)'),
  csv('csv', 'text/csv', 'CSV (.csv)');

  const ReportExportFormat(this.extension, this.mimeType, this.label);
  final String extension;
  final String mimeType;
  final String label;
}

class ExportSaveResult {
  const ExportSaveResult({
    required this.fileName,
    required this.displayPath,
    required this.shareFilePath,
    required this.fileSizeBytes,
  });

  final String fileName;
  final String displayPath;
  final String shareFilePath;
  final int fileSizeBytes;
}

class ReportExportService {
  static const MethodChannel _fileExportChannel =
      MethodChannel('com.retailpos/file_export');

  String buildExportFileName({
    required ReportExportKind kind,
    required ReportExportFormat format,
    DateTime? timestamp,
  }) {
    final now = timestamp ?? DateTime.now();
    final datePart = DateFormat('yyyy-MM-dd_HHmm').format(now);
    return 'Laporan_${kind.fileLabel}_$datePart.${format.extension}';
  }

  Future<Uint8List> exportToPdfBytes({
    required String storeName,
    required ComprehensiveReportEntity report,
    required bool includeProfit,
    ReportExportKind kind = ReportExportKind.penjualan,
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
          pw.Text('${kind.title} ($startStr - $endStr)'),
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
    ReportExportKind kind = ReportExportKind.penjualan,
  }) {
    final excel = Excel.createExcel();
    final summarySheet = excel['Ringkasan'];
    excel.setDefaultSheet('Ringkasan');

    summarySheet.appendRow([TextCellValue('Jenis Laporan'), TextCellValue(kind.title)]);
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
    for (final prod in report.topSellingProducts) {
      productsSheet.appendRow([
        TextCellValue(prod.sku),
        TextCellValue(prod.productName),
        DoubleCellValue(prod.qtySold),
        IntCellValue(prod.revenue),
        if (includeProfit) IntCellValue(prod.grossProfit),
        DoubleCellValue(prod.currentStock),
      ]);
    }

    final paymentSheet = excel['Metode Pembayaran'];
    paymentSheet.appendRow([TextCellValue('Metode'), TextCellValue('Total')]);
    report.paymentMethodTotals.forEach((method, total) {
      paymentSheet.appendRow([TextCellValue(method), IntCellValue(total)]);
    });

    final cashierSheet = excel['Performa Kasir'];
    cashierSheet.appendRow([
      TextCellValue('Kasir'),
      TextCellValue('Jumlah Transaksi'),
      TextCellValue('Total Penjualan'),
    ]);
    for (final c in report.cashierPerformance) {
      cashierSheet.appendRow([
        TextCellValue(c.cashierName),
        IntCellValue(c.transactionCount),
        IntCellValue(c.totalSales),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw const DatabaseFailure('Gagal membuat file Excel laporan.');
    }
    return Uint8List.fromList(encoded);
  }

  Uint8List exportToCsvBytes({
    required ComprehensiveReportEntity report,
    required bool includeProfit,
    ReportExportKind kind = ReportExportKind.penjualan,
  }) {
    final rows = <List<dynamic>>[
      ['Jenis Laporan', kind.title],
      [
        'Periode',
        '${DateTimeHelper.formatDate(report.filter.dateRange.start)} - ${DateTimeHelper.formatDate(report.filter.dateRange.end)}',
      ],
      [],
      ['RINGKASAN', 'NILAI'],
      ['Penjualan Kotor', report.grossSales],
      ['Total Diskon', report.totalDiscounts],
      ['Total Retur', report.totalReturnsRefund],
      ['Penjualan Bersih', report.netSales],
      if (includeProfit) ...[
        ['Total HPP', report.cogsTotal],
        ['Keuntungan Kotor', report.grossProfit],
      ],
      ['Transaksi Selesai', report.completedTransactions],
      ['Transaksi Void', report.voidedTransactions],
      ['Total Pembelian', report.totalPurchases],
      ['Kas Masuk', report.totalCashIn],
      ['Kas Keluar', report.totalCashOut],
      [],
      [
        'SKU',
        'Nama Produk',
        'Qty Terjual',
        'Omzet',
        if (includeProfit) 'Laba Kotor',
        'Stok Saat Ini',
      ],
      ...report.topSellingProducts.map(
        (prod) => [
          prod.sku,
          prod.productName,
          prod.qtySold,
          prod.revenue,
          if (includeProfit) prod.grossProfit,
          prod.currentStock,
        ],
      ),
      [],
      ['Metode Pembayaran', 'Total'],
      ...report.paymentMethodTotals.entries.map((e) => [e.key, e.value]),
    ];

    final csvString = const ListToCsvConverter().convert(rows);
    return Uint8List.fromList(utf8.encode(csvString));
  }

  Future<ExportSaveResult> saveExportFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    String? customDirectoryPath,
  }) async {
    if (bytes.isEmpty) {
      throw const ValidationFailure('Data file export kosong.');
    }

    if (customDirectoryPath != null && customDirectoryPath.isNotEmpty) {
      final outPath = p.join(customDirectoryPath, fileName);
      final file = File(outPath);
      await file.writeAsBytes(bytes, flush: true);
      if (!file.existsSync() || file.lengthSync() <= 0) {
        throw const DatabaseFailure(
          'File gagal diverifikasi di folder tujuan.',
        );
      }
      return ExportSaveResult(
        fileName: fileName,
        displayPath: outPath,
        shareFilePath: outPath,
        fileSizeBytes: file.lengthSync(),
      );
    }

    if (Platform.isAndroid) {
      try {
        final result = await _fileExportChannel
            .invokeMapMethod<String, dynamic>('saveToDownloads', {
          'fileName': fileName,
          'mimeType': mimeType,
          'bytes': bytes,
        });
        if (result == null) {
          throw const DatabaseFailure(
            'MediaStore tidak mengembalikan lokasi file.',
          );
        }
        final size = (result['size'] as int?) ?? 0;
        if (size <= 0) {
          throw const DatabaseFailure(
            'Ukuran file tersimpan 0 byte di penyimpanan.',
          );
        }
        final displayPath = (result['displayPath'] as String?) ??
            'Download/RetailPOS/$fileName';
        final shareTempDir = await getTemporaryDirectory();
        final shareFile = File(p.join(shareTempDir.path, fileName));
        await shareFile.writeAsBytes(bytes, flush: true);

        return ExportSaveResult(
          fileName: fileName,
          displayPath: displayPath,
          shareFilePath: shareFile.path,
          fileSizeBytes: size,
        );
      } on MissingPluginException {
        // Fallback when running under unit tests or non-Android host.
      }
    }

    final dir = await getApplicationDocumentsDirectory();
    final outPath = p.join(dir.path, fileName);
    final file = File(outPath);
    await file.writeAsBytes(bytes, flush: true);
    if (!file.existsSync() || file.lengthSync() <= 0) {
      throw const DatabaseFailure('File gagal disimpan ke penyimpanan.');
    }
    return ExportSaveResult(
      fileName: fileName,
      displayPath: outPath,
      shareFilePath: outPath,
      fileSizeBytes: file.lengthSync(),
    );
  }
}
