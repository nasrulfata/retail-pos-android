import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:share_plus/share_plus.dart';

class SavedPdfResult {
  const SavedPdfResult({
    required this.filePath,
    required this.fileName,
  });

  final String filePath;
  final String fileName;
}

class InvoicePdfService {
  Future<Uint8List> buildPdfBytes(InvoiceEntity invoice) async {
    final doc = pw.Document();

    pw.MemoryImage? logoImage;
    final logoPath = invoice.store.logoPath;
    if (logoPath != null && logoPath.isNotEmpty && File(logoPath).existsSync()) {
      logoImage = pw.MemoryImage(await File(logoPath).readAsBytes());
    }

    pw.MemoryImage? qrisImage;
    final qrisPath = invoice.paymentInfo.qrisImagePath;
    if (invoice.usedQris &&
        qrisPath.isNotEmpty &&
        File(qrisPath).existsSync()) {
      qrisImage = pw.MemoryImage(await File(qrisPath).readAsBytes());
    }

    final dateStr = DateFormat('dd MMMM yyyy').format(invoice.issuedAt);
    final timeStr = DateFormat('HH:mm').format(invoice.issuedAt);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          // 1. Header identitas toko + Judul INVOICE
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (logoImage != null) ...[
                      pw.Image(logoImage, width: 52, height: 52),
                      pw.SizedBox(width: 12),
                    ],
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            invoice.store.storeName,
                            style: pw.TextStyle(
                              fontSize: 16,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          if (invoice.store.address.isNotEmpty)
                            pw.Text(
                              invoice.store.address,
                              style: const pw.TextStyle(fontSize: 10),
                            ),
                          if (invoice.store.phone.isNotEmpty)
                            pw.Text(
                              'Telp: ${invoice.store.phone}',
                              style: const pw.TextStyle(fontSize: 10),
                            ),
                          if (invoice.store.email.isNotEmpty)
                            pw.Text(
                              invoice.store.email,
                              style: const pw.TextStyle(fontSize: 10),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'INVOICE',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.teal800,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _pdfStatusColor(invoice.status),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      invoice.status.label.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.Divider(height: 24, color: PdfColors.grey400),

          // 2. Nomor, Tanggal & Informasi Pelanggan
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Kepada:',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey700,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      invoice.customer.name,
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (invoice.customer.phone.isNotEmpty)
                      pw.Text(
                        'Telp: ${invoice.customer.phone}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    if (invoice.customer.address.isNotEmpty)
                      pw.Text(
                        invoice.customer.address,
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'No: ${invoice.invoiceNumber}',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Tanggal: $dateStr',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.Text(
                    'Waktu: $timeStr WIB',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.Text(
                    'Kasir: ${invoice.cashierName}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 18),

          // 3. Tabel Detail Produk
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignments: const {
              0: pw.Alignment.center,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerLeft,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
              6: pw.Alignment.centerRight,
            },
            headers: const [
              'No',
              'Nama Produk',
              'SKU',
              'Qty',
              'Harga',
              'Diskon',
              'Subtotal',
            ],
            data: invoice.items.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final item = entry.value;
              return [
                '$idx',
                item.productName,
                item.sku,
                CurrencyFormatter.formatNumber(item.qty),
                CurrencyFormatter.formatIdr(item.sellPrice),
                CurrencyFormatter.formatIdr(item.discountAmount),
                CurrencyFormatter.formatIdr(item.lineTotal),
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 16),

          // 4. Ringkasan Pembayaran & Info Metode Pembayaran
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Rincian Pembayaran',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    ...invoice.payments.map(
                      (p) => pw.Text(
                        '• ${p.method.label}: ${CurrencyFormatter.formatIdr(p.amount)}'
                        '${p.referenceNo.isNotEmpty ? ' (Ref: ${p.referenceNo})' : ''}',
                        style: const pw.TextStyle(fontSize: 9),
                      ),
                    ),
                    if (invoice.usedTransfer &&
                        invoice.paymentInfo.hasBankInfo) ...[
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Rekening Transfer:',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (invoice.paymentInfo.bankName.isNotEmpty)
                        pw.Text(
                          'Bank: ${invoice.paymentInfo.bankName}',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      if (invoice.paymentInfo.bankHolder.isNotEmpty)
                        pw.Text(
                          'Atas Nama: ${invoice.paymentInfo.bankHolder}',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      if (invoice.paymentInfo.bankNumber.isNotEmpty)
                        pw.Text(
                          'No. Rekening: ${invoice.paymentInfo.bankNumber}',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                    ],
                    if (invoice.usedQris && invoice.paymentInfo.hasQrisInfo) ...[
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Pembayaran QRIS:',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (invoice.paymentInfo.qrisLabel.isNotEmpty)
                        pw.Text(
                          'Merchant: ${invoice.paymentInfo.qrisLabel}',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      if (invoice.paymentInfo.qrisNote.isNotEmpty)
                        pw.Text(
                          invoice.paymentInfo.qrisNote,
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      if (qrisImage != null) ...[
                        pw.SizedBox(height: 4),
                        pw.Image(qrisImage, width: 72, height: 72),
                      ],
                    ],
                    if (invoice.notes.isNotEmpty) ...[
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Catatan: ${invoice.notes}',
                        style: const pw.TextStyle(fontSize: 9),
                      ),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(width: 20),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  children: [
                    _pdfSummaryRow(
                      'Subtotal',
                      CurrencyFormatter.formatIdr(invoice.subtotal),
                    ),
                    _pdfSummaryRow(
                      'Diskon',
                      '-${CurrencyFormatter.formatIdr(invoice.discountAmount)}',
                    ),
                    if (invoice.taxAmount > 0)
                      _pdfSummaryRow(
                        'Pajak',
                        CurrencyFormatter.formatIdr(invoice.taxAmount),
                      ),
                    if (invoice.extraFee > 0)
                      _pdfSummaryRow(
                        'Biaya Tambahan',
                        CurrencyFormatter.formatIdr(invoice.extraFee),
                      ),
                    pw.Divider(color: PdfColors.grey400),
                    _pdfSummaryRow(
                      'Total Tagihan',
                      CurrencyFormatter.formatIdr(invoice.totalAmount),
                      bold: true,
                    ),
                    _pdfSummaryRow(
                      'Jumlah Dibayar',
                      CurrencyFormatter.formatIdr(invoice.paidAmount),
                    ),
                    _pdfSummaryRow(
                      'Kembalian',
                      CurrencyFormatter.formatIdr(invoice.changeAmount),
                    ),
                    if (invoice.balanceDue > 0)
                      _pdfSummaryRow(
                        'Sisa Tagihan',
                        CurrencyFormatter.formatIdr(invoice.balanceDue),
                        bold: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 24),
          pw.Divider(color: PdfColors.grey300),
          pw.Center(
            child: pw.Text(
              invoice.store.receiptFooter.replaceAll('\n', ' • '),
              style: const pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey700,
              ),
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  /// Saves PDF to a user-selected directory (SAF) or app/Download directory.
  Future<SavedPdfResult> savePdf({
    required InvoiceEntity invoice,
    bool pickDirectory = false,
  }) async {
    final bytes = await buildPdfBytes(invoice);
    String? targetDir;

    if (pickDirectory) {
      targetDir = await FilePicker.platform.getDirectoryPath();
      if (targetDir == null) {
        throw const ValidationFailure('Penyimpanan dibatalkan oleh pengguna.');
      }
    } else {
      final dlDir = await getDownloadsDirectory();
      if (dlDir != null) {
        targetDir = dlDir.path;
      } else {
        final appDir = await getApplicationDocumentsDirectory();
        targetDir = p.join(appDir.path, 'invoices');
      }
    }

    final dir = Directory(targetDir);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    final fileName = invoice.safeFileName;
    final fullPath = p.join(dir.path, fileName);
    final file = File(fullPath);
    await file.writeAsBytes(bytes, flush: true);

    if (!file.existsSync() || file.lengthSync() == 0) {
      throw const DatabaseFailure('File PDF gagal tersimpan ke penyimpanan.');
    }

    return SavedPdfResult(filePath: fullPath, fileName: fileName);
  }

  Future<void> sharePdf(InvoiceEntity invoice) async {
    final bytes = await buildPdfBytes(invoice);
    final tempDir = await getTemporaryDirectory();
    final tempPath = p.join(tempDir.path, invoice.safeFileName);
    final file = File(tempPath);
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [XFile(tempPath, mimeType: 'application/pdf')],
      subject: 'Invoice ${invoice.invoiceNumber} - ${invoice.store.storeName}',
      text:
          'Invoice ${invoice.invoiceNumber} dari ${invoice.store.storeName} '
          'sebesar ${CurrencyFormatter.formatIdr(invoice.totalAmount)}.',
    );
  }

  static PdfColor _pdfStatusColor(InvoiceStatus status) {
    return switch (status) {
      InvoiceStatus.paid => PdfColors.green700,
      InvoiceStatus.partial => PdfColors.orange700,
      InvoiceStatus.unpaid => PdfColors.red700,
      InvoiceStatus.voided => PdfColors.red900,
      InvoiceStatus.returnedPartial => PdfColors.deepOrange700,
      InvoiceStatus.returnedFull => PdfColors.purple700,
    };
  }

  static pw.Widget _pdfSummaryRow(
    String label,
    String value, {
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: bold ? 11 : 10,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }
}
