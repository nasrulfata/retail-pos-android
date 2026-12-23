import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';
import 'package:retail_pos/features/printer/domain/repositories/printer_repository.dart';
import 'package:retail_pos/features/printer/infrastructure/esc_pos_generator.dart';

class LocalPrinterRepository implements PrinterRepository {
  LocalPrinterRepository({
    required AppDatabase db,
    required AuditLogService auditLogService,
  })  : _db = db,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final AuditLogService _auditLogService;

  @override
  Future<List<PrinterDeviceEntity>> getPrinters() async {
    final rows = await (_db.select(_db.printers)
          ..orderBy([
            (p) => OrderingTerm.desc(p.isDefault),
            (p) => OrderingTerm.asc(p.name),
          ]))
        .get();
    return rows.map(_mapPrinter).toList();
  }

  @override
  Future<PrinterDeviceEntity?> getDefaultPrinter() async {
    final row = await (_db.select(_db.printers)
          ..where((p) => p.isDefault.equals(true))
          ..limit(1))
        .getSingleOrNull();
    if (row != null) return _mapPrinter(row);

    final any = await (_db.select(_db.printers)..limit(1)).getSingleOrNull();
    return any != null ? _mapPrinter(any) : null;
  }

  @override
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
  }) async {
    PermissionGuard.require(actor, PermissionCode.printerManage);
    if (name.trim().isEmpty || address.trim().isEmpty) {
      throw const ValidationFailure('Nama dan alamat printer wajib diisi.');
    }

    final now = DateTimeHelper.nowMillis();
    final printerId = id ?? AppUuid.generate();

    await _db.transaction(() async {
      if (isDefault) {
        await _db.update(_db.printers).write(
              const PrintersCompanion(isDefault: Value(false)),
            );
      }

      if (id == null) {
        await _db.into(_db.printers).insert(
              PrintersCompanion.insert(
                id: printerId,
                name: name.trim(),
                connectionType: connectionType.code,
                address: address.trim(),
                port: Value(port),
                paperWidth: Value(paperWidth),
                isDefault: Value(isDefault),
                autoCut: Value(autoCut),
                encoding: Value(encoding),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (_db.update(_db.printers)..where((p) => p.id.equals(id))).write(
          PrintersCompanion(
            name: Value(name.trim()),
            connectionType: Value(connectionType.code),
            address: Value(address.trim()),
            port: Value(port),
            paperWidth: Value(paperWidth),
            isDefault: Value(isDefault),
            autoCut: Value(autoCut),
            encoding: Value(encoding),
            updatedAt: Value(now),
          ),
        );
      }
    });

    await _auditLogService.log(
      userId: actor.id,
      action: id == null ? 'CREATE_PRINTER' : 'UPDATE_PRINTER',
      entityType: 'printers',
      entityId: printerId,
      details: {'name': name.trim(), 'type': connectionType.code},
    );

    final row = await (_db.select(_db.printers)
          ..where((p) => p.id.equals(printerId)))
        .getSingle();
    return _mapPrinter(row);
  }

  @override
  Future<void> setDefaultPrinter({
    required UserEntity actor,
    required String printerId,
  }) async {
    PermissionGuard.require(actor, PermissionCode.printerManage);
    await _db.transaction(() async {
      await _db.update(_db.printers).write(
            const PrintersCompanion(isDefault: Value(false)),
          );
      await (_db.update(_db.printers)..where((p) => p.id.equals(printerId)))
          .write(
        PrintersCompanion(
          isDefault: const Value(true),
          updatedAt: Value(DateTimeHelper.nowMillis()),
        ),
      );
    });
  }

  @override
  Future<void> deletePrinter({
    required UserEntity actor,
    required String printerId,
  }) async {
    PermissionGuard.require(actor, PermissionCode.printerManage);
    await (_db.delete(_db.printers)..where((p) => p.id.equals(printerId))).go();
  }

  @override
  Future<ReceiptStoreInfo> getStoreReceiptInfo() async {
    final row = await (_db.select(_db.storeSettings)
          ..where((s) => s.id.equals(AppConstants.defaultStoreId)))
        .getSingleOrNull();
    if (row == null) {
      return const ReceiptStoreInfo(storeName: AppConstants.appName);
    }
    return ReceiptStoreInfo(
      storeName: row.storeName,
      address: row.address,
      phone: row.phone,
      header: row.receiptHeader,
      footer: row.receiptFooter,
    );
  }

  @override
  Future<PrintJobEntity> createPrintJob({
    String? printerId,
    required String referenceType,
    required String referenceId,
    required List<int> payloadBytes,
  }) async {
    final now = DateTimeHelper.nowMillis();
    final id = AppUuid.generate();
    await _db.into(_db.printJobs).insert(
          PrintJobsCompanion.insert(
            id: id,
            printerId: Value(printerId),
            referenceType: referenceType,
            referenceId: referenceId,
            payloadBase64: base64Encode(payloadBytes),
            status: 'pending',
            attempts: const Value(1),
            createdAt: now,
            updatedAt: now,
          ),
        );
    final row = await (_db.select(_db.printJobs)
          ..where((j) => j.id.equals(id)))
        .getSingle();
    return _mapJob(row);
  }

  @override
  Future<void> updatePrintJobStatus({
    required String jobId,
    required String status,
    String? errorMessage,
  }) async {
    final existing = await (_db.select(_db.printJobs)
          ..where((j) => j.id.equals(jobId)))
        .getSingleOrNull();
    if (existing == null) return;

    await (_db.update(_db.printJobs)..where((j) => j.id.equals(jobId))).write(
      PrintJobsCompanion(
        status: Value(status),
        errorMessage: Value(errorMessage),
        attempts: Value(
          status == 'pending' ? existing.attempts + 1 : existing.attempts,
        ),
        updatedAt: Value(DateTimeHelper.nowMillis()),
      ),
    );
  }

  @override
  Future<List<PrintJobEntity>> getPrintJobs({int limit = 50}) async {
    final rows = await (_db.select(_db.printJobs)
          ..orderBy([(j) => OrderingTerm.desc(j.createdAt)])
          ..limit(limit))
        .get();
    return rows.map(_mapJob).toList();
  }

  PrinterDeviceEntity _mapPrinter(PrinterRow r) {
    return PrinterDeviceEntity(
      id: r.id,
      name: r.name,
      connectionType: PrinterConnectionType.fromCode(r.connectionType),
      address: r.address,
      port: r.port,
      paperWidth: r.paperWidth,
      isDefault: r.isDefault,
      autoCut: r.autoCut,
      encoding: r.encoding,
    );
  }

  PrintJobEntity _mapJob(PrintJobRow r) {
    return PrintJobEntity(
      id: r.id,
      printerId: r.printerId,
      referenceType: r.referenceType,
      referenceId: r.referenceId,
      payloadBase64: r.payloadBase64,
      status: r.status,
      errorMessage: r.errorMessage,
      attempts: r.attempts,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
    );
  }
}
