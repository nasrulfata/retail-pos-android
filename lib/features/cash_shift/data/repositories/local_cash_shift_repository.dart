import 'package:drift/drift.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/services/audit_log_service.dart';
import 'package:retail_pos/core/services/device_id_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/cash_shift/domain/repositories/cash_shift_repository.dart';

class LocalCashShiftRepository implements CashShiftRepository {
  LocalCashShiftRepository({
    required AppDatabase db,
    required DeviceIdService deviceIdService,
    required AuditLogService auditLogService,
  })  : _db = db,
        _deviceIdService = deviceIdService,
        _auditLogService = auditLogService;

  final AppDatabase _db;
  final DeviceIdService _deviceIdService;
  final AuditLogService _auditLogService;

  @override
  Future<CashShiftEntity?> getActiveShiftForCashier(String cashierId) async {
    final row = await (_db.select(_db.cashShifts)
          ..where(
            (s) => s.cashierId.equals(cashierId) & s.status.equals('open'),
          ))
        .getSingleOrNull();
    if (row == null) return null;
    return _mapShift(row);
  }

  @override
  Future<List<CashShiftEntity>> getShiftHistory({int limit = 50}) async {
    final rows = await (_db.select(_db.cashShifts)
          ..orderBy([(s) => OrderingTerm.desc(s.openedAt)])
          ..limit(limit))
        .get();
    final users = await _db.select(_db.users).get();
    final userMap = {for (final u in users) u.id: u.fullName};
    return rows
        .map((r) => _mapShiftWithName(r, userMap[r.cashierId] ?? 'Kasir'))
        .toList();
  }

  @override
  Future<CashShiftEntity> openShift({
    required UserEntity actor,
    required int openingCash,
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.shiftManageOwn);
    if (openingCash < 0) {
      throw const ValidationFailure('Modal awal tidak boleh negatif.');
    }

    final existing = await getActiveShiftForCashier(actor.id);
    if (existing != null) {
      throw const ValidationFailure(
        'Anda masih memiliki shift aktif yang belum ditutup.',
      );
    }

    final now = DateTimeHelper.nowMillis();
    final deviceId = await _deviceIdService.getOrCreateDeviceId();
    final id = AppUuid.generate();

    await _db.into(_db.cashShifts).insert(
          CashShiftsCompanion.insert(
            id: id,
            cashierId: actor.id,
            deviceId: Value(deviceId),
            openingCash: Value(openingCash),
            expectedCash: Value(openingCash),
            status: 'open',
            openedAt: now,
            notes: Value(notes.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await _auditLogService.log(
      userId: actor.id,
      action: 'OPEN_SHIFT',
      entityType: 'cash_shifts',
      entityId: id,
      details: {'opening_cash': openingCash},
    );

    final row = await (_db.select(_db.cashShifts)
          ..where((s) => s.id.equals(id)))
        .getSingle();
    return _mapShiftWithName(row, actor.fullName);
  }

  @override
  Future<void> addCashTransaction({
    required UserEntity actor,
    required String shiftId,
    required String type,
    required int amount,
    required String description,
  }) async {
    PermissionGuard.require(actor, PermissionCode.cashTransactionManage);
    if (type != 'cash_in' && type != 'cash_out') {
      throw const ValidationFailure('Tipe transaksi kas tidak valid.');
    }
    if (amount <= 0) {
      throw const ValidationFailure('Nominal kas harus lebih dari 0.');
    }
    if (description.trim().isEmpty) {
      throw const ValidationFailure('Keterangan kas wajib diisi.');
    }

    final shift = await (_db.select(_db.cashShifts)
          ..where((s) => s.id.equals(shiftId)))
        .getSingleOrNull();
    if (shift == null) {
      throw const NotFoundFailure('Shift tidak ditemukan.');
    }
    if (shift.status != 'open') {
      throw const ValidationFailure(
        'Shift sudah ditutup dan tidak dapat diubah.',
      );
    }

    final id = AppUuid.generate();
    await _db.into(_db.cashTransactions).insert(
          CashTransactionsCompanion.insert(
            id: id,
            shiftId: shiftId,
            type: type,
            amount: amount,
            description: description.trim(),
            userId: actor.id,
            createdAt: DateTimeHelper.nowMillis(),
          ),
        );

    await _auditLogService.log(
      userId: actor.id,
      action: type == 'cash_in' ? 'CASH_IN' : 'CASH_OUT',
      entityType: 'cash_transactions',
      entityId: id,
      details: {'shift_id': shiftId, 'amount': amount},
    );
  }

  @override
  Future<ShiftSummaryEntity> getShiftSummary(String shiftId) async {
    final shiftRow = await (_db.select(_db.cashShifts)
          ..where((s) => s.id.equals(shiftId)))
        .getSingleOrNull();
    if (shiftRow == null) {
      throw const NotFoundFailure('Shift tidak ditemukan.');
    }

    final shift = await _mapShift(shiftRow);

    final salesRows = await (_db.select(_db.sales)
          ..where(
            (s) =>
                s.shiftId.equals(shiftId) &
                s.status.equals('completed') &
                s.deletedAt.isNull(),
          ))
        .get();

    final breakdown = <String, int>{};
    var cashSalesTotal = 0;
    var nonCashSalesTotal = 0;

    if (salesRows.isNotEmpty) {
      final saleIds = salesRows.map((s) => s.id).toList();
      final totalChange = salesRows.fold<int>(0, (sum, s) => sum + s.changeAmount);
      final payments = await (_db.select(_db.salePayments)
            ..where((p) => p.saleId.isIn(saleIds)))
          .get();

      for (final p in payments) {
        breakdown[p.method] = (breakdown[p.method] ?? 0) + p.amount;
        if (p.method == 'cash') {
          cashSalesTotal += p.amount;
        } else {
          nonCashSalesTotal += p.amount;
        }
      }
      // Cash actually kept in drawer excludes change given back to customer
      cashSalesTotal = (cashSalesTotal - totalChange).clamp(0, cashSalesTotal);
      if (breakdown.containsKey('cash')) {
        breakdown['cash'] = cashSalesTotal;
      }
    }

    final cashTxRows = await (_db.select(_db.cashTransactions)
          ..where((t) => t.shiftId.equals(shiftId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();

    var cashInTotal = 0;
    var cashOutTotal = 0;
    for (final tx in cashTxRows) {
      if (tx.type == 'cash_in') {
        cashInTotal += tx.amount;
      } else {
        cashOutTotal += tx.amount;
      }
    }

    // Cash refunds from returns linked to sales in this shift
    var cashRefundTotal = 0;
    if (salesRows.isNotEmpty) {
      final saleIds = salesRows.map((s) => s.id).toList();
      final returnsRows = await (_db.select(_db.returns)
            ..where(
              (r) =>
                  r.saleId.isIn(saleIds) &
                  r.refundMethod.equals('cash') &
                  r.deletedAt.isNull(),
            ))
          .get();
      for (final r in returnsRows) {
        cashRefundTotal += r.refundAmount;
      }
    }

    final expectedCash = ShiftSummaryEntity.calculateExpectedCash(
      openingCash: shift.openingCash,
      cashSalesTotal: cashSalesTotal,
      cashInTotal: cashInTotal,
      cashOutTotal: cashOutTotal,
      cashRefundTotal: cashRefundTotal,
    );

    return ShiftSummaryEntity(
      shift: shift,
      cashSalesTotal: cashSalesTotal,
      nonCashSalesTotal: nonCashSalesTotal,
      cashInTotal: cashInTotal,
      cashOutTotal: cashOutTotal,
      cashRefundTotal: cashRefundTotal,
      expectedCash: expectedCash,
      transactionCount: salesRows.length,
      paymentBreakdown: breakdown,
      cashTransactions: cashTxRows
          .map(
            (t) => CashTransactionEntity(
              id: t.id,
              shiftId: t.shiftId,
              type: t.type,
              amount: t.amount,
              description: t.description,
              userId: t.userId,
              createdAt: DateTime.fromMillisecondsSinceEpoch(t.createdAt),
            ),
          )
          .toList(),
    );
  }

  @override
  Future<CashShiftEntity> closeShift({
    required UserEntity actor,
    required String shiftId,
    required int actualCash,
    String notes = '',
  }) async {
    PermissionGuard.require(actor, PermissionCode.shiftManageOwn);
    if (actualCash < 0) {
      throw const ValidationFailure('Uang aktual tidak boleh negatif.');
    }

    final summary = await getShiftSummary(shiftId);
    if (!summary.shift.isOpen) {
      throw const ValidationFailure(
        'Shift sudah ditutup dan tidak dapat diubah.',
      );
    }

    final expected = summary.expectedCash;
    final difference = actualCash - expected;
    final now = DateTimeHelper.nowMillis();

    await (_db.update(_db.cashShifts)..where((s) => s.id.equals(shiftId))).write(
      CashShiftsCompanion(
        expectedCash: Value(expected),
        actualCash: Value(actualCash),
        differenceCash: Value(difference),
        status: const Value('closed'),
        closedAt: Value(now),
        notes: Value(notes.trim().isEmpty ? summary.shift.notes : notes.trim()),
        updatedAt: Value(now),
      ),
    );

    await _auditLogService.log(
      userId: actor.id,
      action: 'CLOSE_SHIFT',
      entityType: 'cash_shifts',
      entityId: shiftId,
      details: {
        'expected_cash': expected,
        'actual_cash': actualCash,
        'difference_cash': difference,
      },
    );

    final updated = await (_db.select(_db.cashShifts)
          ..where((s) => s.id.equals(shiftId)))
        .getSingle();
    return _mapShift(updated);
  }

  Future<CashShiftEntity> _mapShift(CashShiftRow row) async {
    final user = await (_db.select(_db.users)
          ..where((u) => u.id.equals(row.cashierId)))
        .getSingleOrNull();
    return _mapShiftWithName(row, user?.fullName ?? 'Kasir');
  }

  CashShiftEntity _mapShiftWithName(CashShiftRow row, String cashierName) {
    return CashShiftEntity(
      id: row.id,
      cashierId: row.cashierId,
      cashierName: cashierName,
      openingCash: row.openingCash,
      expectedCash: row.expectedCash,
      actualCash: row.actualCash,
      differenceCash: row.differenceCash,
      status: row.status,
      openedAt: DateTime.fromMillisecondsSinceEpoch(row.openedAt),
      closedAt: row.closedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.closedAt!)
          : null,
      notes: row.notes,
    );
  }
}
