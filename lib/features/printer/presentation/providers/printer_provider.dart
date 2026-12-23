import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/printer/data/repositories/local_printer_repository.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';
import 'package:retail_pos/features/printer/domain/repositories/printer_repository.dart';
import 'package:retail_pos/features/printer/infrastructure/esc_pos_generator.dart';
import 'package:retail_pos/features/printer/infrastructure/print_service.dart';
import 'package:retail_pos/features/printer/infrastructure/printer_transport.dart';

final printerRepositoryProvider = Provider<PrinterRepository>((ref) {
  return LocalPrinterRepository(
    db: ref.watch(appDatabaseProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final escPosGeneratorProvider = Provider<EscPosGenerator>((ref) {
  return EscPosGenerator();
});

final androidPrinterBridgeProvider = Provider<AndroidChannelPrinterBridge>((ref) {
  return AndroidChannelPrinterBridge();
});

final printServiceProvider = Provider<PrintService>((ref) {
  final bridge = ref.watch(androidPrinterBridgeProvider);
  return PrintService(
    repository: ref.watch(printerRepositoryProvider),
    generator: ref.watch(escPosGeneratorProvider),
    lanTransport: const LanPrinterTransport(),
    bluetoothTransport: BluetoothPrinterTransport(bridge),
    usbTransport: UsbPrinterTransport(bridge),
  );
});

final printersListProvider = FutureProvider<List<PrinterDeviceEntity>>((ref) {
  return ref.watch(printerRepositoryProvider).getPrinters();
});

final printJobsListProvider = FutureProvider<List<PrintJobEntity>>((ref) {
  return ref.watch(printerRepositoryProvider).getPrintJobs();
});
