import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';

class ReceiptStoreInfo {
  const ReceiptStoreInfo({
    required this.storeName,
    this.address = '',
    this.phone = '',
    this.header = '',
    this.footer = 'Terima kasih\nSelamat berbelanja',
  });

  final String storeName;
  final String address;
  final String phone;
  final String header;
  final String footer;
}

class ReceiptOutput {
  const ReceiptOutput({
    required this.bytes,
    required this.previewText,
  });

  final List<int> bytes;
  final String previewText;
}

/// Pure Dart ESC/POS generator & receipt template builder separated from POS business logic.
/// Supports 58mm (32 chars/line) and 80mm (48 chars/line), left/center/right alignment,
/// Indonesian Rupiah formatting, and optional paper cut.
class EscPosGenerator {
  static const List<int> _escInit = [0x1B, 0x40];
  static const List<int> _alignLeft = [0x1B, 0x61, 0x00];
  static const List<int> _alignCenter = [0x1B, 0x61, 0x01];
  static const List<int> _alignRight = [0x1B, 0x61, 0x02];
  static const List<int> _boldOn = [0x1B, 0x45, 0x01];
  static const List<int> _boldOff = [0x1B, 0x45, 0x00];
  static const List<int> _cutPaper = [0x1D, 0x56, 0x42, 0x00];

  static final NumberFormat _rupiahNumber =
      NumberFormat.decimalPattern('id_ID');

  static String formatRupiahAmount(int amount) => _rupiahNumber.format(amount);

  ReceiptOutput buildSaleReceipt({
    required ReceiptStoreInfo store,
    required SaleEntity sale,
    required String cashierName,
    int paperWidth = 58,
    bool autoCut = true,
    List<String> paymentInfoLines = const [],
  }) {
    final width = paperWidth >= 80 ? 48 : 32;
    final buf = <int>[];
    final preview = StringBuffer();

    void writeCenter(String text, {bool bold = false}) {
      buf.addAll(_alignCenter);
      if (bold) buf.addAll(_boldOn);
      for (final line in _wrapText(text, width)) {
        buf.addAll(_encodeLine(line));
        preview.writeln(_centerLine(line, width));
      }
      if (bold) buf.addAll(_boldOff);
    }

    void writeLeft(String text, {bool bold = false}) {
      buf.addAll(_alignLeft);
      if (bold) buf.addAll(_boldOn);
      for (final line in _wrapText(text, width)) {
        buf.addAll(_encodeLine(line));
        preview.writeln(line);
      }
      if (bold) buf.addAll(_boldOff);
    }

    void writePair(String left, String right, {bool bold = false}) {
      buf.addAll(_alignLeft);
      if (bold) buf.addAll(_boldOn);
      final line = _formatPair(left, right, width);
      buf.addAll(_encodeLine(line));
      preview.writeln(line);
      if (bold) buf.addAll(_boldOff);
    }

    void writeDivider() {
      writeLeft('-' * width);
    }

    buf.addAll(_escInit);

    writeCenter(store.storeName, bold: true);
    if (store.address.isNotEmpty) writeCenter(store.address);
    if (store.phone.isNotEmpty) writeCenter(store.phone);
    if (store.header.isNotEmpty) writeCenter(store.header);
    writeDivider();

    final dateStr = DateFormat('dd/MM/yyyy HH:mm')
        .format(sale.completedAt ?? sale.createdAt);
    writeLeft('No: ${sale.invoiceNumber}');
    writeLeft('Tanggal: $dateStr');
    writeLeft('Kasir: $cashierName');
    writeDivider();

    for (final item in sale.items) {
      writeLeft(item.productName);
      final qtyStr = item.qty == item.qty.roundToDouble()
          ? '${item.qty.toInt()}'
          : '${item.qty}';
      final leftPart = '$qtyStr x ${formatRupiahAmount(item.sellPrice)}';
      final rightPart = formatRupiahAmount(item.lineTotal);
      writePair(leftPart, rightPart);
      if (item.discountAmount > 0) {
        writePair('  Diskon item', '-${formatRupiahAmount(item.discountAmount)}');
      }
    }

    writeDivider();
    writePair('Subtotal', formatRupiahAmount(sale.subtotal));
    if (sale.discountAmount > 0) {
      writePair('Diskon', '-${formatRupiahAmount(sale.discountAmount)}');
    }
    if (sale.taxAmount > 0) {
      writePair('Pajak', formatRupiahAmount(sale.taxAmount));
    }
    if (sale.extraFee > 0) {
      writePair('Biaya Tambahan', formatRupiahAmount(sale.extraFee));
    }
    writePair('TOTAL', formatRupiahAmount(sale.totalAmount), bold: true);

    for (final p in sale.payments) {
      writePair(p.method.label, formatRupiahAmount(p.amount));
    }
    writePair('Kembalian', formatRupiahAmount(sale.changeAmount));
    if (paymentInfoLines.isNotEmpty) {
      writeDivider();
      for (final infoLine in paymentInfoLines) {
        if (infoLine.trim().isNotEmpty) {
          writeLeft(infoLine.trim());
        }
      }
    }
    writeDivider();

    for (final footerLine in store.footer.split('\n')) {
      if (footerLine.trim().isNotEmpty) {
        writeCenter(footerLine.trim());
      }
    }

    buf.addAll(_encodeLine(''));
    buf.addAll(_encodeLine(''));
    if (autoCut) {
      buf.addAll(_cutPaper);
    }

    return ReceiptOutput(bytes: buf, previewText: preview.toString());
  }

  ReceiptOutput buildShiftReceipt({
    required ReceiptStoreInfo store,
    required ShiftSummaryEntity summary,
    int paperWidth = 58,
    bool autoCut = true,
  }) {
    final width = paperWidth >= 80 ? 48 : 32;
    final buf = <int>[];
    final preview = StringBuffer();

    void writeCenter(String text, {bool bold = false}) {
      buf.addAll(_alignCenter);
      if (bold) buf.addAll(_boldOn);
      for (final line in _wrapText(text, width)) {
        buf.addAll(_encodeLine(line));
        preview.writeln(_centerLine(line, width));
      }
      if (bold) buf.addAll(_boldOff);
    }

    void writePair(String left, String right, {bool bold = false}) {
      buf.addAll(_alignLeft);
      if (bold) buf.addAll(_boldOn);
      final line = _formatPair(left, right, width);
      buf.addAll(_encodeLine(line));
      preview.writeln(line);
      if (bold) buf.addAll(_boldOff);
    }

    void writeLeft(String text) {
      buf.addAll(_alignLeft);
      for (final line in _wrapText(text, width)) {
        buf.addAll(_encodeLine(line));
        preview.writeln(line);
      }
    }

    buf.addAll(_escInit);
    writeCenter(store.storeName, bold: true);
    writeCenter('LAPORAN SHIFT KASIR', bold: true);
    writeLeft('-' * width);
    writeLeft('Kasir: ${summary.shift.cashierName}');
    writeLeft(
      'Buka: ${DateFormat('dd/MM/yyyy HH:mm').format(summary.shift.openedAt)}',
    );
    if (summary.shift.closedAt != null) {
      writeLeft(
        'Tutup: ${DateFormat('dd/MM/yyyy HH:mm').format(summary.shift.closedAt!)}',
      );
    }
    writeLeft('-' * width);
    writePair('Modal Awal', formatRupiahAmount(summary.shift.openingCash));
    writePair('Penjualan Tunai', formatRupiahAmount(summary.cashSalesTotal));
    writePair('Non-Tunai', formatRupiahAmount(summary.nonCashSalesTotal));
    writePair('Kas Masuk', formatRupiahAmount(summary.cashInTotal));
    writePair('Kas Keluar', formatRupiahAmount(summary.cashOutTotal));
    writePair('Retur Tunai', formatRupiahAmount(summary.cashRefundTotal));
    writeLeft('-' * width);
    writePair('Saldo Diharapkan', formatRupiahAmount(summary.expectedCash), bold: true);
    if (summary.shift.actualCash != null) {
      writePair('Uang Aktual', formatRupiahAmount(summary.shift.actualCash!));
      writePair('Selisih', formatRupiahAmount(summary.shift.differenceCash ?? 0));
    }
    writeLeft('-' * width);
    buf.addAll(_encodeLine(''));
    buf.addAll(_encodeLine(''));
    if (autoCut) {
      buf.addAll(_cutPaper);
    }

    return ReceiptOutput(bytes: buf, previewText: preview.toString());
  }

  ReceiptOutput buildTestReceipt({
    required ReceiptStoreInfo store,
    required String printerName,
    int paperWidth = 58,
    bool autoCut = true,
  }) {
    final width = paperWidth >= 80 ? 48 : 32;
    final buf = <int>[];
    final preview = StringBuffer();

    void writeLine(List<int> align, String text, String previewLine) {
      buf.addAll(align);
      buf.addAll(_encodeLine(text));
      preview.writeln(previewLine);
    }

    buf.addAll(_escInit);
    buf.addAll(_boldOn);
    writeLine(_alignCenter, store.storeName, _centerLine(store.storeName, width));
    buf.addAll(_boldOff);
    writeLine(_alignCenter, 'TEST PRINT ${paperWidth}MM', _centerLine('TEST PRINT ${paperWidth}MM', width));
    writeLine(_alignLeft, '-' * width, '-' * width);
    writeLine(_alignLeft, 'Rata Kiri', 'Rata Kiri');
    writeLine(_alignCenter, 'Rata Tengah', _centerLine('Rata Tengah', width));
    writeLine(_alignRight, 'Rata Kanan', 'Rata Kanan'.padLeft(width));
    writeLine(_alignLeft, _formatPair('Printer', printerName, width), _formatPair('Printer', printerName, width));
    writeLine(_alignLeft, _formatPair('Nominal', 'Rp 125.000', width), _formatPair('Nominal', 'Rp 125.000', width));
    writeLine(_alignLeft, '-' * width, '-' * width);
    writeLine(_alignCenter, 'Koneksi Printer OK', _centerLine('Koneksi Printer OK', width));
    buf.addAll(_encodeLine(''));
    buf.addAll(_encodeLine(''));
    if (autoCut) {
      buf.addAll(_cutPaper);
    }

    return ReceiptOutput(bytes: buf, previewText: preview.toString());
  }

  static String _formatPair(String left, String right, int width) {
    final cleanLeft = _sanitizeAscii(left);
    final cleanRight = _sanitizeAscii(right);
    final space = width - cleanLeft.length - cleanRight.length;
    if (space >= 1) {
      return '$cleanLeft${' ' * space}$cleanRight';
    }
    final maxLeft = (width - cleanRight.length - 1).clamp(1, width);
    return '${cleanLeft.substring(0, maxLeft)} $cleanRight';
  }

  static String _centerLine(String text, int width) {
    if (text.length >= width) return text;
    final leftPad = ((width - text.length) / 2).floor();
    return '${' ' * leftPad}$text';
  }

  static List<String> _wrapText(String text, int width) {
    final clean = _sanitizeAscii(text);
    if (clean.length <= width) return [clean];
    final lines = <String>[];
    for (var i = 0; i < clean.length; i += width) {
      final end = (i + width < clean.length) ? i + width : clean.length;
      lines.add(clean.substring(i, end));
    }
    return lines;
  }

  static List<int> _encodeLine(String line) {
    return [...latin1.encode(_sanitizeAscii(line)), 0x0A];
  }

  static String _sanitizeAscii(String input) {
    return input.replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
  }
}
