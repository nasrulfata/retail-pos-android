import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';

/// Parses CSV/Excel product sheets and builds Excel exports.
class ProductImportExportService {
  static const List<String> headers = [
    'SKU',
    'Barcode',
    'Nama Produk',
    'Harga Modal',
    'Harga Jual',
    'Harga Grosir',
    'Stok',
    'Stok Minimum',
    'Deskripsi',
  ];

  List<ProductInput> parseCsvBytes(Uint8List bytes) {
    final content = utf8.decode(bytes, allowMalformed: true);
    final rows = const CsvToListConverter(eol: '\n').convert(content);
    return _rowsToProductInputs(rows);
  }

  List<ProductInput> parseExcelBytes(Uint8List bytes) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      throw const ValidationFailure('File Excel kosong.');
    }
    final firstSheet = excel.tables.values.first;
    final rows = firstSheet.rows
        .map((r) => r.map((cell) => cell?.value?.toString() ?? '').toList())
        .toList();
    return _rowsToProductInputs(rows);
  }

  Uint8List exportToExcelBytes(List<ProductEntity> products) {
    final excel = Excel.createExcel();
    final sheetName = excel.getDefaultSheet() ?? 'Produk';
    final sheet = excel[sheetName];

    sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());

    for (final p in products) {
      sheet.appendRow([
        TextCellValue(p.sku),
        TextCellValue(p.barcode ?? ''),
        TextCellValue(p.name),
        IntCellValue(p.costPrice),
        IntCellValue(p.sellPrice),
        IntCellValue(p.wholesalePrice),
        DoubleCellValue(p.stockQty),
        DoubleCellValue(p.minStock),
        TextCellValue(p.description),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw const DatabaseFailure('Gagal membuat file Excel.');
    }
    return Uint8List.fromList(encoded);
  }

  List<ProductInput> _rowsToProductInputs(List<List<dynamic>> rows) {
    if (rows.length < 2) {
      throw const ValidationFailure(
        'File harus memiliki header dan minimal 1 baris data.',
      );
    }

    final results = <ProductInput>[];
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final sku = _cellString(row, 0);
      final name = _cellString(row, 2);
      if (sku.isEmpty && name.isEmpty) continue;
      if (sku.isEmpty || name.isEmpty) {
        throw ValidationFailure(
          'Baris ${i + 1}: SKU dan Nama Produk wajib diisi.',
        );
      }

      results.add(
        ProductInput(
          sku: sku,
          barcode: _cellString(row, 1),
          name: name,
          costPrice: _cellInt(row, 3),
          sellPrice: _cellInt(row, 4),
          wholesalePrice: _cellInt(row, 5),
          stockQty: _cellDouble(row, 6),
          minStock: _cellDouble(row, 7),
          description: _cellString(row, 8),
        ),
      );
    }
    return results;
  }

  String _cellString(List<dynamic> row, int index) {
    if (index >= row.length || row[index] == null) return '';
    return row[index].toString().trim();
  }

  int _cellInt(List<dynamic> row, int index) {
    final s = _cellString(row, index);
    return int.tryParse(s) ?? double.tryParse(s)?.round() ?? 0;
  }

  double _cellDouble(List<dynamic> row, int index) {
    final s = _cellString(row, index);
    return double.tryParse(s) ?? 0;
  }
}
