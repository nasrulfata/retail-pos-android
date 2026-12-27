import 'dart:convert';

import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';
import 'package:retail_pos/features/printer/domain/repositories/printer_repository.dart';
import 'package:retail_pos/features/printer/infrastructure/esc_pos_generator.dart';
import 'package:retail_pos/features/printer/infrastructure/printer_transport.dart';

class PrintExecutionResult {
  const PrintExecutionResult({
    required this.success,
    this.jobId,
    this.errorMessage,
  });

  final bool success;
  final String? jobId;
  final String? errorMessage;
}

class PrintService {
  PrintService({
    required PrinterRepository repository,
    required EscPosGenerator generator,
    required ThermalPrinterTransport lanTransport,
    required ThermalPrinterTransport bluetoothTransport,
    required ThermalPrinterTransport usbTransport,
  })  : _repo = repository,
        _generator = generator,
        _lanTransport = lanTransport,
        _bluetoothTransport = bluetoothTransport,
        _usbTransport = usbTransport;

  final PrinterRepository _repo;
  final EscPosGenerator _generator;
  final ThermalPrinterTransport _lanTransport;
  final ThermalPrinterTransport _bluetoothTransport;
  final ThermalPrinterTransport _usbTransport;

  ThermalPrinterTransport _transportFor(PrinterConnectionType type) {
    return switch (type) {
      PrinterConnectionType.lan => _lanTransport,
      PrinterConnectionType.bluetooth => _bluetoothTransport,
      PrinterConnectionType.usb => _usbTransport,
    };
  }

  Future<PrintExecutionResult> printSaleReceipt({
    required SaleEntity sale,
    required String cashierName,
    PrinterDeviceEntity? printer,
    List<String> paymentInfoLines = const [],
  }) async {
    final targetPrinter = printer ?? await _repo.getDefaultPrinter();
    final store = await _repo.getStoreReceiptInfo();
    final output = _generator.buildSaleReceipt(
      store: store,
      sale: sale,
      cashierName: cashierName,
      paperWidth: targetPrinter?.paperWidth ?? 58,
      autoCut: targetPrinter?.autoCut ?? true,
      paymentInfoLines: paymentInfoLines,
    );

    return _executePrint(
      printer: targetPrinter,
      referenceType: 'sale',
      referenceId: sale.id,
      bytes: output.bytes,
    );
  }

  Future<PrintExecutionResult> printShiftReceipt({
    required ShiftSummaryEntity summary,
    PrinterDeviceEntity? printer,
  }) async {
    final targetPrinter = printer ?? await _repo.getDefaultPrinter();
    final store = await _repo.getStoreReceiptInfo();
    final output = _generator.buildShiftReceipt(
      store: store,
      summary: summary,
      paperWidth: targetPrinter?.paperWidth ?? 58,
      autoCut: targetPrinter?.autoCut ?? true,
    );

    return _executePrint(
      printer: targetPrinter,
      referenceType: 'shift',
      referenceId: summary.shift.id,
      bytes: output.bytes,
    );
  }

  Future<PrintExecutionResult> testPrint(PrinterDeviceEntity printer) async {
    final store = await _repo.getStoreReceiptInfo();
    final output = _generator.buildTestReceipt(
      store: store,
      printerName: printer.name,
      paperWidth: printer.paperWidth,
      autoCut: printer.autoCut,
    );

    return _executePrint(
      printer: printer,
      referenceType: 'test',
      referenceId: printer.id,
      bytes: output.bytes,
    );
  }

  Future<PrintExecutionResult> retryPrintJob(PrintJobEntity job) async {
    final printers = await _repo.getPrinters();
    final printer = printers.where((p) => p.id == job.printerId).firstOrNull ??
        await _repo.getDefaultPrinter();
    if (printer == null) {
      return const PrintExecutionResult(
        success: false,
        errorMessage: 'Tidak ada printer yang dikonfigurasi.',
      );
    }

    final bytes = base64Decode(job.payloadBase64);
    try {
      await _transportFor(printer.connectionType).sendBytes(printer, bytes);
      await _repo.updatePrintJobStatus(jobId: job.id, status: 'success');
      return PrintExecutionResult(success: true, jobId: job.id);
    } catch (e) {
      final msg = e.toString();
      await _repo.updatePrintJobStatus(
        jobId: job.id,
        status: 'failed',
        errorMessage: msg,
      );
      return PrintExecutionResult(
        success: false,
        jobId: job.id,
        errorMessage: msg,
      );
    }
  }

  Future<PrintExecutionResult> _executePrint({
    required PrinterDeviceEntity? printer,
    required String referenceType,
    required String referenceId,
    required List<int> bytes,
  }) async {
    final job = await _repo.createPrintJob(
      printerId: printer?.id,
      referenceType: referenceType,
      referenceId: referenceId,
      payloadBytes: bytes,
    );

    if (printer == null) {
      const msg = 'Printer default belum diatur.';
      await _repo.updatePrintJobStatus(
        jobId: job.id,
        status: 'failed',
        errorMessage: msg,
      );
      return PrintExecutionResult(
        success: false,
        jobId: job.id,
        errorMessage: msg,
      );
    }

    try {
      await _transportFor(printer.connectionType).sendBytes(printer, bytes);
      await _repo.updatePrintJobStatus(jobId: job.id, status: 'success');
      return PrintExecutionResult(success: true, jobId: job.id);
    } catch (e) {
      final msg = e.toString();
      await _repo.updatePrintJobStatus(
        jobId: job.id,
        status: 'failed',
        errorMessage: msg,
      );
      return PrintExecutionResult(
        success: false,
        jobId: job.id,
        errorMessage: msg,
      );
    }
  }
}
