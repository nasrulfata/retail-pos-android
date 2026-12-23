import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';
import 'package:retail_pos/features/printer/infrastructure/esc_pos_generator.dart';

abstract class PrinterRepository {
  Future<List<PrinterDeviceEntity>> getPrinters();
  Future<PrinterDeviceEntity?> getDefaultPrinter();

  Future<PrinterDeviceEntity> savePrinter({
    required UserEntity actor,
    String? id,
    required String name,
    required PrinterConnectionType connectionType,
    required String address,
    int port = 9100,
    int paperWidth = 58,
    bool isDefault = false,
    bool autoCut = true,
    String encoding = 'CP437',
  });

  Future<void> setDefaultPrinter({
    required UserEntity actor,
    required String printerId,
  });

  Future<void> deletePrinter({
    required UserEntity actor,
    required String printerId,
  });

  Future<ReceiptStoreInfo> getStoreReceiptInfo();

  Future<PrintJobEntity> createPrintJob({
    String? printerId,
    required String referenceType,
    required String referenceId,
    required List<int> payloadBytes,
  });

  Future<void> updatePrintJobStatus({
    required String jobId,
    required String status, // success | failed
    String? errorMessage,
  });

  Future<List<PrintJobEntity>> getPrintJobs({int limit = 50});
}
